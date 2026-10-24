#!/usr/bin/env python3
"""تجهيز داتا الفلوس (T05، T10): تحويل Kaggle وRoboflow وEgyCurrency وصورنا لشكل YOLO واحد، وتقسيمها، وتقرير العدد.

الاستخدام (من فولدر model/):
  python prepare_data.py --kaggle K --roboflow R --egycurrency E --ours O --list-names   # الأسامي الحقيقية وربطها بإيه بس
  python prepare_data.py --kaggle K --roboflow R --egycurrency E --ours O                 # التجهيز كله في data/ain/

كل --kaggle و--roboflow و--egycurrency و--ours اختياري، وممكن يتكرر لو فيه أكتر من فولدر.
صور الفئات القليلة بتتكرر في images/train بس (rep2_…، rep3_…) عشان تاخد وزن أكبر (oversample في data_config.yaml).

بيقف قبل ما يكتب أي حاجة لو:
  2 = فيه اسم فئة مش في classes.yaml (أو إعداد غلط)
  3 = فيه اسم لسه مش متأكد (confirmed: false) موجود في الداتا: راجعه وخليه true
  4 = التقسيم فيه ورقة أو صور شبه بعض في قسمين (مش المفروض يحصل أبدًا)
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import shutil
import sys
from pathlib import Path

import yaml

from ain_data.balance import class_repeats, image_repeats
from ain_data.config import DEFAULT_CLASSES, DEFAULT_CONFIG, MODEL_DIR, SOURCES, ConfigError, load_classes, load_config
from ain_data.convert import name_inventory, scan_source, to_items
from ain_data.report import build_report, names_table
from ain_data.split import SPLITS, make_split, verify_split

EXIT_OK = 0
EXIT_UNKNOWN_NAME = 2
EXIT_UNCONFIRMED = 3
EXIT_BAD_SPLIT = 4

DEFAULT_OUT = MODEL_DIR / "data" / "ain"


def parse_args(argv):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--kaggle", type=Path, action="append", default=[])
    p.add_argument("--roboflow", type=Path, action="append", default=[])
    p.add_argument("--egycurrency", type=Path, action="append", default=[])
    p.add_argument("--ours", type=Path, action="append", default=[])
    p.add_argument("--out", type=Path, default=DEFAULT_OUT)
    p.add_argument("--classes", type=Path, default=DEFAULT_CLASSES)
    p.add_argument("--config", type=Path, default=DEFAULT_CONFIG)
    p.add_argument("--list-names", action="store_true", help="اطبع الأسامي الحقيقية في كل مصدر وعددها واتربطت بإيه، ووقف")
    args = p.parse_args(argv)
    if not any(getattr(args, s) for s in SOURCES):
        p.error("لازم مصدر واحد على الأقل: --kaggle أو --roboflow أو --egycurrency أو --ours")
    return args


def _output_name(root_label: str, rel: str) -> str:
    digest = hashlib.sha1(rel.encode("utf-8")).hexdigest()[:8]
    return f"{root_label}_{digest}_{Path(rel).name}"


def write_output(out: Path, items, result, table, report: str, repeats: dict[str, int] | None = None) -> None:
    for sub in ("images", "labels"):
        if (out / sub).exists():
            shutil.rmtree(out / sub)
    for s in SPLITS:
        (out / "images" / s).mkdir(parents=True, exist_ok=True)
        (out / "labels" / s).mkdir(parents=True, exist_ok=True)
    index = {cid: i for i, cid in enumerate(table.ids)}
    rows = []
    for it in items:
        name = _output_name(it.root_label, it.rel)
        split = result.split.get(it.key, "")
        dropped = result.dropped.get(it.key, "")
        repeat = (repeats or {}).get(it.key, 1)
        if not dropped:
            lines = [f"{index[b.class_id]} {b.xc:.6f} {b.yc:.6f} {b.w:.6f} {b.h:.6f}" for b in it.boxes]
            for copy_name in [name] + [f"rep{k}_{name}" for k in range(2, repeat + 1)]:
                shutil.copy2(it.path, out / "images" / split / copy_name)
                (out / "labels" / split / Path(copy_name).with_suffix(".txt")).write_text(
                    "\n".join(lines) + ("\n" if lines else ""), encoding="utf-8"
                )
        rows.append(
            {
                "split": split,
                "dropped": dropped,
                "file": name if not dropped else "",
                "source": it.source,
                "original": it.key,
                "group": result.group[it.key],
                "note_id": it.note_id or "",
                "date": it.date or "",
                "boxes": ";".join(f"{b.class_id}:{b.side}" for b in it.boxes),
                "conditions": ";".join(f"{k}:{w}" for k, w in it.conditions),
                "repeat": repeat if not dropped else "",
            }
        )
    with open(out / "manifest.csv", "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0]) if rows else ["split"])
        writer.writeheader()
        writer.writerows(rows)
    has_test = any(v == "test" for v in result.split.values())
    data_yaml = {
        "path": str(out.resolve()),
        "train": "images/train",
        "val": "images/val",
        **({"test": "images/test"} if has_test else {}),
        "names": dict(enumerate(table.ids)),
    }
    (out / "data.yaml").write_text(yaml.safe_dump(data_yaml, allow_unicode=True, sort_keys=False), encoding="utf-8")
    (out / "report.md").write_text(report, encoding="utf-8")


def run(argv=None) -> int:
    args = parse_args(argv)
    try:
        table = load_classes(args.classes)
        cfg = load_config(args.config)
        raws, problems = [], []
        for source in SOURCES:
            roots = getattr(args, source)
            for n, root in enumerate(roots, 1):
                label = source if len(roots) == 1 else f"{source}{n}"
                r, p = scan_source(source, root, label, cfg)
                raws += r
                problems += p
    except ConfigError as exc:
        print(f"✗ {exc}", file=sys.stderr)
        return EXIT_UNKNOWN_NAME

    rows = name_inventory(raws, table)
    print("## الأسامي الأصلية في كل مصدر\n")
    print("\n".join(names_table(rows)))
    print()
    if args.list_names:
        print(f"{len(raws)} صورة. ده عرض بس، مفيش حاجة اتكتبت.")
        return EXIT_OK

    unknown = [r for r in rows if r["mapping"] is None]
    unconfirmed = [r for r in rows if r["mapping"] is not None and not r["mapping"].confirmed]
    if unknown:
        print("✗ أسامي مش في classes.yaml (زوّدها في aliases أو ignore):", file=sys.stderr)
        for r in unknown:
            print(f"  - {r['source']}: '{r['name']}' ({r['count']} مربع)", file=sys.stderr)
        return EXIT_UNKNOWN_NAME
    if unconfirmed:
        print("✗ أسامي لسه مش متأكدة (confirmed: false). راجعها على عينة صور، وبعدين خليها true في classes.yaml:", file=sys.stderr)
        for r in unconfirmed:
            m = r["mapping"]
            target = "ignore" if m.ignored else m.class_id
            print(f"  - {r['source']}: '{r['name']}' ({r['count']} مربع) -> {target}" + (f" — {m.note}" if m.note else ""), file=sys.stderr)
        return EXIT_UNCONFIRMED

    items, more = to_items(raws, table, cfg)
    problems += more
    items.sort(key=lambda it: it.key)
    result = make_split(items, cfg)
    bad = verify_split(items, result)
    if bad:
        print("✗ التقسيم فيه مشاكل:", file=sys.stderr)
        for b in bad:
            print(f"  - {b}", file=sys.stderr)
        return EXIT_BAD_SPLIT

    repeats = class_repeats(items, result.split, cfg)
    report = build_report(items, result, table, cfg, problems, rows, repeats)
    args.out.mkdir(parents=True, exist_ok=True)
    write_output(args.out, items, result, table, report, image_repeats(items, result.split, repeats))
    print(report)
    print(f"\n✓ الداتا جاهزة في {args.out}")
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(run())
