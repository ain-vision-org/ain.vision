#!/usr/bin/env python3
"""تجهيز داتا الفلوس (T05، T10): تحويل مصادر الداتا الجاهزة وصورنا لشكل YOLO واحد، وتقسيمها، وتقرير العدد.

الاستخدام (من فولدر model/):
  python prepare_data.py --source egycurrency=E --source roboflow=R --extra kaggle=K --ours O --list-names   # الأسامي وربطها بإيه بس
  python prepare_data.py --source egycurrency=E --source roboflow=R --extra kaggle=K --ours O                 # التجهيز كله في data/ain/

--source اسم=فولدر: مصدر قوي (T10). --extra اسم=فولدر: مصدر إضافي. --ours فولدر: صورنا. كلهم بيتكرروا.
اسم المصدر هو اللي في source: في classes.yaml، فالأرقام في مصدر ماتتلخبطش مع نفس الرقم في مصدر تاني.
لو نفس الصورة في مصدرين، نسخة الأقوى بتفضل: صورنا، وبعدين --source بالترتيب، وبعدين --extra بالترتيب.
مصدر مالقيناش فيه ولا مربع (أو ملف الأسامي ناقص) بيتعدّى وبيتكتب السبب. والمصدر الإضافي اللي فيه اسم مش في
classes.yaml أو لسه مش متأكد بيتعدّى كمان، من غير ما يوقف التجهيز.
صور الفئات القليلة بتتكرر في images/train بس (rep2_…، rep3_…) عشان تاخد وزن أكبر (oversample في data_config.yaml).

بيقف قبل ما يكتب أي حاجة لو:
  2 = فيه اسم فئة مش في classes.yaml في مصدر قوي أو صورنا (أو إعداد غلط، أو مفيش ولا مصدر فيه مربعات)
  3 = فيه اسم لسه مش متأكد (confirmed: false) في مصدر قوي أو صورنا: راجعه وخليه true
  4 = التقسيم فيه ورقة أو صور شبه بعض في قسمين (مش المفروض يحصل أبدًا)
  5 = مفيش ولا مصدر فيه صور بمربعات
--sources-csv: جدول المصادر (دخل ولا لأ وليه وكام صورة) بيتكتب هنا في كل الحالات، حتى لو وقف.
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
from ain_data.config import (
    DEFAULT_CLASSES, DEFAULT_CONFIG, MODEL_DIR, OURS, ConfigError, check_source_name, load_classes, load_config,
)
from ain_data.convert import NO_LABEL, name_inventory, scan_source, to_items
from ain_data.guess import guess, yaml_line
from ain_data.report import build_report, names_table, sources_table
from ain_data.split import DROP_CROSS_COPY, SPLITS, make_split, verify_split

EXIT_OK = 0
EXIT_UNKNOWN_NAME = 2
EXIT_UNCONFIRMED = 3
EXIT_BAD_SPLIT = 4
EXIT_NO_DATA = 5

DEFAULT_OUT = MODEL_DIR / "data" / "ain"
STRONG, EXTRA = "strong", "extra"


def _named(text: str) -> tuple[str, Path]:
    if "=" not in text:
        raise argparse.ArgumentTypeError(f"لازم اسم=فولدر: {text}")
    name, path = text.split("=", 1)
    try:
        return check_source_name(name), Path(path)
    except ConfigError as exc:
        raise argparse.ArgumentTypeError(str(exc)) from exc


def parse_args(argv):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--source", type=_named, action="append", default=[], help="مصدر قوي: اسم=فولدر")
    p.add_argument("--extra", type=_named, action="append", default=[], help="مصدر إضافي: اسم=فولدر")
    p.add_argument("--ours", type=Path, action="append", default=[])
    p.add_argument("--out", type=Path, default=DEFAULT_OUT)
    p.add_argument("--classes", type=Path, default=DEFAULT_CLASSES)
    p.add_argument("--config", type=Path, default=DEFAULT_CONFIG)
    p.add_argument("--sources-csv", type=Path, help="جدول المصادر بيتكتب هنا في كل الحالات (حتى لو وقف)")
    p.add_argument("--list-names", action="store_true", help="اطبع الأسامي الحقيقية في كل مصدر وعددها واتربطت بإيه، ووقف")
    args = p.parse_args(argv)
    if not (args.source or args.extra or args.ours):
        p.error("لازم مصدر واحد على الأقل: --source أو --extra أو --ours")
    names = [n for n, _ in args.source + args.extra]
    if OURS in names or len(set(names)) != len(names):
        p.error("كل مصدر لازم اسمه يبقى مختلف، ومش ours")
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


def _scan_all(args, cfg) -> tuple[list, list, list[dict]]:
    """بيقرا كل مصدر لوحده. المصدر اللي فيه مشكلة بيتعدّى بسببه من غير ما يوقف الباقي."""
    specs = [(n, root, STRONG) for n, root in args.source] + [(n, root, EXTRA) for n, root in args.extra]
    specs += [(OURS, root, OURS) for root in args.ours]
    raws, problems, sources = [], [], []
    for k, (name, root, level) in enumerate(specs):
        ours_n = k - len(args.source) - len(args.extra) + 1
        label = f"{OURS}{ours_n}" if name == OURS and len(args.ours) > 1 else name
        info = {"source": name, "label": label, "level": level, "used": False, "reason": "", "images": 0, "kept": None, "cross": None}
        sources.append(info)
        try:
            r, p = scan_source(name, root, label, cfg)
        except (ConfigError, ValueError, OSError) as exc:  # مصدر واحد بايظ مايوقفش الباقي
            info["reason"] = str(exc) if isinstance(exc, ConfigError) else f"{type(exc).__name__}: {exc}"[:200]
            continue
        info["images"] = len(r) + sum(1 for x in p if x.kind == NO_LABEL)  # كل الصور، حتى اللي من غير مربعات
        if not any(x.boxes for x in r):
            info["reason"] = "مفيش ولا صورة فيها مربعات (تصنيف بس، أو فورمات مش مدعوم: لازم YOLO txt أو VOC xml)"
            continue
        info["used"] = True
        raws += r
        problems += p
    return raws, problems, sources


def _guess_block(rows) -> list[str]:
    unknown = [r for r in rows if r["mapping"] is None]
    if not unknown:
        return []
    lines = ["## أسامي جديدة مش في classes.yaml (ابعت الجزء ده لـ Claude Code بعد ما تبص على الصور)", "", "```yaml"]
    lines += [yaml_line(r["source"], r["name"], guess(r["name"])) for r in unknown]
    return lines + ["```", ""]


def run(argv=None) -> int:
    args = parse_args(argv)
    try:
        table = load_classes(args.classes)
        cfg = load_config(args.config)
    except ConfigError as exc:
        print(f"✗ {exc}", file=sys.stderr)
        return EXIT_UNKNOWN_NAME
    raws, problems, sources = _scan_all(args, cfg)
    order = [s["source"] for s in sources]

    rows = name_inventory(raws, table, order)
    print("## الأسامي الأصلية في كل مصدر (القوي الأول، وبعده الإضافي)\n")
    print("\n".join(names_table(rows)))
    print()
    print("\n".join(_guess_block(rows)))

    # المصدر الإضافي اللي فيه اسم مش متربط أو مش متأكد بيتعدّى؛ القوي وصورنا بيوقفوا التجهيز
    level = {s["source"]: s["level"] for s in sources}
    for s in sources:
        if s["used"] and s["level"] == EXTRA:
            mine = [r for r in rows if r["source"] == s["source"]]
            if any(r["mapping"] is None for r in mine):
                s["used"], s["reason"] = False, "فيه أسامي مش في classes.yaml (ابعت الربط لـ Claude Code)"
            elif any(not r["mapping"].confirmed for r in mine):
                s["used"], s["reason"] = False, "فيه أسامي لسه مش متأكدة (confirmed: false)"
    def finish(code: int) -> int:
        if args.sources_csv:
            args.sources_csv.parent.mkdir(parents=True, exist_ok=True)
            with open(args.sources_csv, "w", newline="", encoding="utf-8") as f:
                writer = csv.DictWriter(f, fieldnames=list(sources[0]))
                writer.writeheader()
                writer.writerows(sources)
        return code

    print("## المصادر\n")
    print("\n".join(sources_table(sources)))
    print()
    if args.list_names:
        print(f"{len(raws)} صورة. ده عرض بس، مفيش حاجة اتكتبت في الداتا.")
        return finish(EXIT_OK)

    used = {s["source"] for s in sources if s["used"]}
    raws = [r for r in raws if r.source in used]
    rows = [r for r in rows if r["source"] in used]
    labels = {s["label"] for s in sources if s["used"]}
    problems = [p for p in problems if p.path.split("/", 1)[0] in labels]  # مشاكل المصادر اللي اتعدّت مش في التقرير
    if not raws:
        print("✗ مفيش ولا مصدر فيه صور بمربعات (شوف جدول المصادر فوق).", file=sys.stderr)
        return finish(EXIT_NO_DATA)
    unknown = [r for r in rows if r["mapping"] is None]
    unconfirmed = [r for r in rows if r["mapping"] is not None and not r["mapping"].confirmed]
    if unknown:
        print("✗ أسامي مش في classes.yaml (زوّدها في aliases أو ignore):", file=sys.stderr)
        for r in unknown:
            print(f"  - {r['source']}: '{r['name']}' ({r['count']} مربع)", file=sys.stderr)
        return finish(EXIT_UNKNOWN_NAME)
    if unconfirmed:
        print("✗ أسامي لسه مش متأكدة (confirmed: false). راجعها على عينة صور، وبعدين خليها true في classes.yaml:", file=sys.stderr)
        for r in unconfirmed:
            m = r["mapping"]
            target = "ignore" if m.ignored else m.class_id
            print(f"  - {r['source']}: '{r['name']}' ({r['count']} مربع) -> {target}" + (f" — {m.note}" if m.note else ""), file=sys.stderr)
        return finish(EXIT_UNCONFIRMED)

    items, more = to_items(raws, table, cfg)
    problems += more
    items.sort(key=lambda it: it.key)
    rank = {name: i for i, name in enumerate(order) if level[name] != OURS}
    result = make_split(items, cfg, rank)
    bad = verify_split(items, result)
    if bad:
        print("✗ التقسيم فيه مشاكل:", file=sys.stderr)
        for b in bad:
            print(f"  - {b}", file=sys.stderr)
        return finish(EXIT_BAD_SPLIT)

    for s in sources:
        mine = [it for it in items if it.source == s["source"] and it.root_label == s["label"]]
        s["kept"] = sum(1 for it in mine if it.key not in result.dropped)
        s["cross"] = sum(1 for it in mine if result.dropped.get(it.key) == DROP_CROSS_COPY)
    repeats = class_repeats(items, result.split, cfg)
    report = build_report(items, result, table, cfg, problems, rows, repeats, sources)
    args.out.mkdir(parents=True, exist_ok=True)
    write_output(args.out, items, result, table, report, image_repeats(items, result.split, repeats))
    args.sources_csv = args.sources_csv or args.out / "sources.csv"
    print(report)
    print(f"\n✓ الداتا جاهزة في {args.out}")
    return finish(EXIT_OK)


if __name__ == "__main__":
    sys.exit(run())
