#!/usr/bin/env python3
"""تقييم موديل الفلوس (T06، T10): بيقرا predictions.csv ويكتب reports/metrics.md.

predictions.csv (النوت بوك بيكتبه): سطر لكل ورقة، فيه image,true_class,pred_class,confidence,clean,note_size.
  - ورقة الموديل ماشافهاش: pred_class = none و confidence = 0  (بتتحسب «مش متأكد»)
  - مربع الموديل رسمه على حاجة مش فلوس: true_class = background  (بيتحسب غلط لو فوق الحد العالي)
  - clean = 1: صورة مراجعة «نضيفة»، مفيش ولا ورقة فيها شبه ورقة في التدريب. الحدّين بيتحسبوا منها.
  - note_size (T10، اختياري): حجم الورقة في الصورة = جذر (عرض × طول) المربع من 0 لـ 1. صغير = بعيد.

الاستخدام (من فولدر model/):
  python evaluate.py --predictions runs/predictions.csv
  python evaluate.py --predictions runs/predictions.csv --baseline runs/predictions_t06.csv   # T10: مقارنة بموديل T06 على نفس الصور
"""

from __future__ import annotations

import argparse
import csv
from pathlib import Path

import numpy as np
import yaml
from PIL import Image, ImageOps

from ain_data.dedup import hash_variants, popcount

MODEL_DIR = Path(__file__).resolve().parent
NONE = "none"  # الموديل ماقالش حاجة
BACKGROUND = "background"  # مفيش ورقة حقيقية هنا


def load_settings(path: Path = MODEL_DIR / "data_config.yaml") -> dict:
    return yaml.safe_load(path.read_text(encoding="utf-8"))["evaluate"]


# ---------- من صورة واحدة لسطور predictions.csv ----------

def iou(a, b) -> float:
    """نسبة تداخل مربعين (x1, y1, x2, y2)."""
    w = min(a[2], b[2]) - max(a[0], b[0])
    h = min(a[3], b[3]) - max(a[1], b[1])
    if w <= 0 or h <= 0:
        return 0.0
    inter = w * h
    area = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1])
    return inter / (area - inter)


def read_label_file(path: Path, names: list[str]) -> list[tuple[str, tuple]]:
    """ملف مربعات YOLO (class xc yc w h) -> [(اسم الفئة, (x1, y1, x2, y2))]."""
    boxes = []
    for line in path.read_text(encoding="utf-8").split("\n"):
        if line.strip():
            c, xc, yc, w, h = line.split()
            xc, yc, w, h = float(xc), float(yc), float(w), float(h)
            boxes.append((names[int(c)], (xc - w / 2, yc - h / 2, xc + w / 2, yc + h / 2)))
    return boxes


def match_image(truth, preds, iou_min: float) -> list[tuple[str, str, float]]:
    """بيربط كل ورقة حقيقية بأعلى توقّع ثقة راكب عليها.

    truth: [(class, box)]، preds: [(class, confidence, box)].
    بيرجّع [(true_class, pred_class, confidence, note_size)]. note_size = 0 للـ background.
    """
    rows = []
    free = list(range(len(truth)))  # الورق اللي لسه ماتربطش
    for cls, conf, box in sorted(preds, key=lambda p: -p[1]):
        best = max(free, key=lambda i: iou(truth[i][1], box), default=None)
        if best is not None and iou(truth[best][1], box) >= iou_min:
            free.remove(best)
            rows.append((truth[best][0], cls, conf, note_size(truth[best][1])))
        else:
            rows.append((BACKGROUND, cls, conf, 0.0))
    rows += [(truth[i][0], NONE, 0.0, note_size(truth[i][1])) for i in free]
    return rows


def note_size(box) -> float:
    """حجم الورقة في الصورة: جذر (عرض × طول) المربع. 0.1 = بعيدة، 0.5 = قريبة."""
    return round(max(0.0, (box[2] - box[0]) * (box[3] - box[1])) ** 0.5, 4)


# ---------- صور المراجعة النضيفة ----------

def crop_hashes(image: Path, boxes) -> list[np.ndarray]:
    """بصمة (8 أوضاع) لكل ورقة من جوه مربعها بس، عشان نفس الورقة على خلفية تانية تبان زي بعض."""
    with Image.open(image) as img:
        gray = ImageOps.exif_transpose(img).convert("L")
    w, h = gray.size
    out = []
    for _, (x1, y1, x2, y2) in boxes:
        left, top = int(x1 * w), int(y1 * h)
        crop = gray.crop((left, top, max(int(x2 * w), left + 1), max(int(y2 * h), top + 1)))
        out.append(hash_variants(np.asarray(crop.resize((32, 32), Image.BILINEAR), dtype=np.uint8)))
    return out


def split_hashes(data_dir: Path, split: str, names: list[str]) -> dict[str, list[np.ndarray]]:
    """لكل صورة في القسم (images/<split>): بصمات الورق اللي فيها."""
    hashes = {}
    for image in sorted((data_dir / "images" / split).iterdir()):
        label = data_dir / "labels" / split / (image.stem + ".txt")
        hashes[str(image)] = crop_hashes(image, read_label_file(label, names))
    return hashes


def clean_images(val: dict, train: dict, max_distance: int) -> set[str]:
    """صور المراجعة اللي مفيش ولا ورقة فيها شبه أي ورقة في التدريب (حتى لو مقلوبة أو متلفّة)."""
    train_base = np.array([h[0] for hashes in train.values() for h in hashes], dtype=np.uint64)

    def seen_in_train(h) -> bool:
        return len(train_base) > 0 and popcount(train_base[:, None] ^ h[None, :]).min() <= max_distance

    return {image for image, hashes in val.items() if not any(seen_in_train(h) for h in hashes)}


def read_predictions(path: Path) -> list[dict]:
    with open(path, encoding="utf-8") as f:
        return [{**r, "confidence": float(r["confidence"])} for r in csv.DictReader(f)]


# ---------- الأرقام ----------

def is_note(r) -> bool:
    return r["true_class"] != BACKGROUND


def confident_wrong(rows, high: float) -> int:
    """قال فئة غلط وهو فوق الحد العالي (ورقة اتقالت غلط، أو حاجة مش فلوس اتقالت فلوس)."""
    return sum(r["confidence"] >= high and r["pred_class"] != r["true_class"] for r in rows)


def unsure(rows, high: float) -> int:
    """ورقة حقيقية الموديل ماقالش عليها رقم (من غير نت: تحت الحد العالي = «مش متأكد»)."""
    return sum(is_note(r) and r["confidence"] < high for r in rows)


def grid(step: float) -> list[float]:
    return [round(step * i, 4) for i in range(1, round(1 / step))]


def suggest_high(rows, max_wrong_rate: float, step: float) -> float | None:
    """أقل حد عالي «غلط وهو واثق» عنده مش أكتر من النسبة المسموحة. None = مفيش حد بينفع."""
    notes = sum(map(is_note, rows))
    for t in grid(step):
        if confident_wrong(rows, t) <= max_wrong_rate * notes:
            return t
    return None


def suggest_low(rows, high: float, min_accuracy: float, step: float) -> float:
    """اقتراح (مش من التحليل): بنقسم الثقة تحت الحد العالي لشرايح (... 0.60–0.65، 0.65–0.70).
    بننزل من الحد العالي شريحة شريحة، ونقف عند أول شريحة الموديل فيها صح أقل من min_accuracy.
    الحد الواطي = آخر شريحة نجحت. الشريحة الفاضية بنعدّيها. لو أول شريحة فشلت: الواطي = العالي."""
    low = high
    for t in reversed([t for t in grid(step) if t < high]):
        part = [r for r in rows if t <= r["confidence"] < min(t + step, high)]
        if part and sum(r["pred_class"] == r["true_class"] for r in part) < min_accuracy * len(part):
            break
        low = t
    return low


def per_class(rows, high: float) -> dict[str, dict]:
    """لكل فئة: عدد الورق، والدقة (أول توقّع صح)، وقال صح وهو واثق، و«مش متأكد»."""
    stats = {}
    for cls in sorted({r["true_class"] for r in rows if is_note(r)}):
        mine = [r for r in rows if r["true_class"] == cls]
        right = [r for r in mine if r["pred_class"] == cls]
        stats[cls] = {
            "count": len(mine),
            "accuracy": len(right) / len(mine),
            "confident_right": sum(r["confidence"] >= high for r in right) / len(mine),
            "unsure": unsure(mine, high) / len(mine),
        }
    return stats


SIZE_LABELS = ("صغيرة (بعيدة)", "متوسطة", "كبيرة (قريبة)")


def by_size(rows, high: float, edges: list[float]) -> list[dict]:
    """T10: الورق حسب حجمه في الصورة (عشان «لازم أقرّب الورقة أوي»). فاضي لو مفيش note_size."""
    notes = [r for r in rows if is_note(r) and r.get("note_size") not in (None, "")]
    if not notes:
        return []
    bounds = [0.0, *edges, float("inf")]
    out = []
    for label, lo, hi in zip(SIZE_LABELS, bounds, bounds[1:]):
        part = [r for r in notes if lo <= float(r["note_size"]) < hi]
        out.append({
            "label": f"{label}: {lo:.2f}–{hi:.2f}" if hi != float("inf") else f"{label}: {lo:.2f} وأكبر",
            "count": len(part),
            "accuracy": sum(r["pred_class"] == r["true_class"] for r in part) / len(part) if part else None,
            "unsure": unsure(part, high) / len(part) if part else None,
        })
    return out


def confusion(rows) -> tuple[list[str], list[str], list[list[int]]]:
    """جدول الغلطات: الصفوف الفئة الصح، والأعمدة الموديل قال إيه (من غير حد)."""
    true_labels = sorted({r["true_class"] for r in rows} - {BACKGROUND}) + [BACKGROUND]
    pred_labels = sorted({r["pred_class"] for r in rows} - {NONE}) + [NONE]
    matrix = [[0] * len(pred_labels) for _ in true_labels]
    for r in rows:
        matrix[true_labels.index(r["true_class"])][pred_labels.index(r["pred_class"])] += 1
    return true_labels, pred_labels, matrix


def evaluate(rows, settings: dict, thresholds: tuple | None = None) -> dict:
    """الأرقام كلها. thresholds = (العالي، اتلاقى؟، الواطي): لو None بنقترحهم من نفس السطور."""
    step = settings["threshold_step"]
    if thresholds is None:
        high = suggest_high(rows, settings["max_confident_wrong"], step)
        found = high is not None
        high = high if found else 1.0
        thresholds = (high, found, suggest_low(rows, high, settings["min_band_accuracy"], step))
    high, found, low = thresholds
    temporary = max(settings["temporary_high"], high)
    return {
        "notes": sum(map(is_note, rows)),
        "images": len({r["image"] for r in rows}),
        "high": high,
        "high_found": found,
        "low": low,
        "confident_wrong": confident_wrong(rows, high),
        "confident_wrong_background": confident_wrong([r for r in rows if not is_note(r)], high),
        "unsure": unsure(rows, high),
        "temporary_high": temporary,
        "temporary_confident_wrong": confident_wrong(rows, temporary),
        "temporary_unsure": unsure(rows, temporary),
        "accuracy": sum(r["pred_class"] == r["true_class"] for r in rows if is_note(r)) / max(1, sum(map(is_note, rows))),
        "per_class": per_class(rows, high),
        "confusion": confusion(rows),
        "sweep": [(t, confident_wrong(rows, t), unsure(rows, t)) for t in grid(step)],
        "by_size": by_size(rows, temporary, settings["size_edges"]),
    }


def evaluate_both(rows, settings: dict) -> tuple[dict | None, dict]:
    """(النضيفة، الكل). الحدّين من النضيفة؛ لو مفيش ورق نضيف (None) بيتحسبوا من الكل."""
    clean_rows = [r for r in rows if str(r.get("clean", "1")) == "1"]
    clean = evaluate(clean_rows, settings) if any(map(is_note, clean_rows)) else None
    chosen = clean or evaluate(rows, settings)
    everything = evaluate(rows, settings, (chosen["high"], chosen["high_found"], chosen["low"]))
    return clean, everything


def evaluate_baseline(rows, chosen: dict, settings: dict) -> tuple[dict | None, dict]:
    """موديل T06 على نفس الصور وبنفس الحدّين بتوع الموديل الجديد (chosen)."""
    thresholds = (chosen["high"], chosen["high_found"], chosen["low"])
    clean_rows = [r for r in rows if str(r.get("clean", "1")) == "1"]
    clean = evaluate(clean_rows, settings, thresholds) if any(map(is_note, clean_rows)) else None
    return clean, evaluate(rows, settings, thresholds)


# ---------- التقرير ----------

def pct(x: float) -> str:
    return f"{100 * x:.1f}%"


def count(k: int, n: int) -> str:
    return f"{k} ({pct(k / n)})" if n else "—"


def table(header: list, body: list[list]) -> list[str]:
    lines = ["| " + " | ".join(map(str, header)) + " |", "|" + "---|" * len(header)]
    return lines + ["| " + " | ".join(map(str, row)) + " |" for row in body]


def details(title: str, r: dict) -> list[str]:
    """جدول تغيير الحد، ولكل فئة، وجدول الغلطات لمجموعة صور واحدة."""
    n = r["notes"]
    true_labels, pred_labels, matrix = r["confusion"]
    return [
        f"## {title}",
        "",
        "### لو غيّرنا الحد العالي",
        "",
        *table(["الحد العالي", "غلط وهو واثق", "مش متأكد"], [[f"{t:.2f}", count(w, n), count(u, n)] for t, w, u in r["sweep"]]),
        "",
        "### لكل فئة",
        "",
        *table(
            ["الفئة", "عدد الورق", "الدقة", "قال صح وهو واثق", "مش متأكد"],
            [[c, s["count"], pct(s["accuracy"]), pct(s["confident_right"]), pct(s["unsure"])] for c, s in r["per_class"].items()],
        ),
        "",
        "### جدول الغلطات",
        "",
        f"الصف = الفئة الصح، والعمود = الموديل قال إيه (من غير حد). `{NONE}` = ماشافهاش، `{BACKGROUND}` = مربع على حاجة مش فلوس.",
        "",
        *table(["الصح \\ قال"] + pred_labels, [[t] + row for t, row in zip(true_labels, matrix)]),
        "",
        *size_table(r),
    ]


def size_table(r: dict) -> list[str]:
    if not r.get("by_size"):
        return []
    return [
        f"### حسب حجم الورقة في الصورة (عند المؤقت {r['temporary_high']:.2f})",
        "",
        "الحجم = جذر (عرض × طول) مربع الورقة من الصورة. الصغيرة = الورقة بعيدة عن الكاميرا.",
        "",
        *table(
            ["الحجم", "عدد الورق", "الدقة", "مش متأكد"],
            [[s["label"], s["count"], pct(s["accuracy"]) if s["count"] else "—", pct(s["unsure"]) if s["count"] else "—"]
             for s in r["by_size"]],
        ),
        "",
    ]


def comparison(new: dict, old: dict) -> list[str]:
    """T10: الموديل الجديد جنب موديل T06 على نفس صور المراجعة وبنفس الحد المؤقت."""
    t = new["temporary_high"]
    n = new["notes"]
    lines = [
        "## المقارنة بموديل T06 (نفس صور المراجعة، نفس الحد)",
        "",
        f"الموديلين اتشغّلوا على **نفس** صور المراجعة الجديدة، وبنفس الحد اللي في التطبيق ({t:.2f}). "
        "موديل T06 شاف شوية من الصور دي وهو بيتدرّب (التقسيم القديم كان فيه تسريب)، فالمقارنة **في صالحه**: "
        "لو الجديد أحسن، فالفرق حقيقي.",
        "",
        *table(
            ["المقياس", "T06", "الجديد (T10)"],
            [
                ["الدقة (أول توقّع، من غير حد)", pct(old["accuracy"]), pct(new["accuracy"])],
                [f"رقم غلط وهو واثق (عند {t:.2f})", count(old["temporary_confident_wrong"], n), count(new["temporary_confident_wrong"], n)],
                [f"«مش متأكد» من غير نت (عند {t:.2f})", count(old["temporary_unsure"], n), count(new["temporary_unsure"], n)],
            ]
            + [
                [f"الدقة: {c}", pct(old["per_class"][c]["accuracy"]) if c in old["per_class"] else "—", pct(s["accuracy"])]
                for c, s in new["per_class"].items()
            ]
            + [
                [f"«مش متأكد»: ورقة {a['label']}", pct(b["unsure"]) if b["count"] else "—", pct(a["unsure"]) if a["count"] else "—"]
                for a, b in zip(new["by_size"], old["by_size"])
            ],
        ),
        "",
        "أرقام T06 اللي اتكتبت وقتها (على المراجعة القديمة اللي كان فيها تسريب): الدقة 100%، و«مش متأكد» 3.7% عند 0.90. "
        "الأرقام اللي فوق أصدق لأنها على مراجعة مفيهاش نفس الورقة اللي في التدريب.",
        "",
    ]
    return lines


# ---------- T10c: صورنا لوحدها، والفئات من غير داتا، والاختبار ----------

OURS_GROUP, READY_GROUP = "صورنا", "الداتا الجاهزة"


def sources_from_manifest(path: Path) -> dict[str, str]:
    """من manifest.csv بتاع prepare_data.py: اسم الصورة في الداتا -> المصدر (ours، roboflow، …)."""
    with open(path, encoding="utf-8", newline="") as f:
        return {r["file"]: r["source"] for r in csv.DictReader(f) if r.get("file")}


def source_group(image: str, sources: dict[str, str]) -> str | None:
    """«صورنا» أو «الداتا الجاهزة» لصورة في predictions.csv (بالاسم بس، من غير الفولدر)."""
    source = sources.get(Path(image).name)
    if source is None:
        return None
    return OURS_GROUP if source == "ours" else READY_GROUP


def by_source_section(rows, sources: dict[str, str], settings: dict, chosen: dict) -> list[str]:
    """جدول: صورنا لوحدها والداتا الجاهزة لوحدها، بنفس الحدّين. صورنا أقرب للحقيقة لحد صور الاختبار."""
    thresholds = (chosen["high"], chosen["high_found"], chosen["low"])
    groups = {}
    for name in (OURS_GROUP, READY_GROUP):
        mine = [r for r in rows if source_group(r["image"], sources) == name]
        if any(map(is_note, mine)):
            groups[name] = evaluate(mine, settings, thresholds)
    if not groups:
        return []
    t = chosen["temporary_high"] if "temporary_high" in chosen else max(settings["temporary_high"], chosen["high"])
    sets = list(groups.items())
    return [
        "## صورنا لوحدها والداتا الجاهزة لوحدها (T10c)",
        "",
        "صور المراجعة من **صورنا** هي الأقرب لاستخدام التطبيق الحقيقي لحد ما صور الاختبار تيجي، فبصّ عليها الأول.",
        "",
        *table(
            ["المقياس"] + [name for name, _ in sets],
            [
                ["الصور / الورق"] + [f"{s['images']} / {s['notes']}" for _, s in sets],
                [f"رقم غلط وهو واثق (عند المؤقت {t:.2f})"] + [count(s["temporary_confident_wrong"], s["notes"]) for _, s in sets],
                [f"«مش متأكد» من غير نت (عند المؤقت {t:.2f})"] + [count(s["temporary_unsure"], s["notes"]) for _, s in sets],
                ["الدقة (أول توقّع، من غير حد)"] + [pct(s["accuracy"]) for _, s in sets],
            ],
        ),
        "",
    ]


def train_box_counts(labels_dir: Path, names: list[str]) -> dict[str, int]:
    """عدد مربعات التدريب لكل فئة (من labels/train)."""
    counts = {n: 0 for n in names}
    for label in Path(labels_dir).glob("*.txt"):
        for line in label.read_text(encoding="utf-8").splitlines():
            if line.strip():
                counts[names[int(line.split()[0])]] += 1
    return counts


def no_data_section(train_counts: dict[str, int]) -> list[str]:
    """الفئات اللي مالهاش ولا مربع تدريب: الموديل مش هيتعلمها (بتفضل في القايمة بنفس الترتيب عشان التطبيق)."""
    empty = [c for c, n in train_counts.items() if n == 0]
    if not empty:
        return []
    return [
        "## فئات مالهاش داتا تدريب",
        "",
        *[f"- **`{c}`: 0 مربع تدريب**، فالموديل **ماتعلّمهاش**. فاضلة في قايمة الفئات بنفس الترتيب عشان التطبيق "
          "(اللي بيتجاهلها لحد دلوقتي)، وأي رقم ليها في الجداول مالوش معنى." for c in empty],
        "",
    ]


def test_section(test_rows, settings: dict, minimum_images: int) -> list[str]:
    """الاختبار من صورنا (ورق تاني ويوم تاني). مفيش أو قليل = «الاختبار ناقص» والحد المؤقت فاضل زي ما هو."""
    images = len({r["image"] for r in test_rows})
    if not any(map(is_note, test_rows)):
        return [
            "## الاختبار",
            "",
            f"⚠ **الاختبار ناقص:** مفيش صور اختبار في الداتا (فولدر «test - اختبار» على Drive لسه مااتعملش). "
            f"الحد العالي فاضل **{settings['temporary_high']:.2f} مؤقت**، والأرقام فوق من المراجعة بس.",
            "",
        ]
    r = evaluate(test_rows, settings)
    lines = [
        "## الاختبار (صورنا: ورق تاني ويوم تاني)",
        "",
        f"- الصور / الورق: {r['images']} / {r['notes']}",
        f"- **الحد العالي المقترح من الاختبار: {r['high']:.2f}**"
        + ("" if r["high_found"] else " ⚠ مفيش حد بيحقق النسبة المسموحة"),
        f"- رقم غلط وهو واثق (عند {r['high']:.2f}): {count(r['confident_wrong'], r['notes'])}",
        f"- «مش متأكد» من غير نت (عند {r['high']:.2f}): {count(r['unsure'], r['notes'])}",
        f"- عند المؤقت {r['temporary_high']:.2f}: غلط وهو واثق {count(r['temporary_confident_wrong'], r['notes'])}، "
        f"و«مش متأكد» {count(r['temporary_unsure'], r['notes'])}",
        f"- الدقة: {pct(r['accuracy'])}",
    ]
    if images < minimum_images:
        lines.append(f"- ⚠ **الاختبار ناقص:** {images} صورة بس (أقل من {minimum_images})، فالحد المقترح لسه مايتعتمدش.")
    return lines + [""]


def write_report(clean: dict | None, everything: dict, settings: dict, out: Path,
                 baseline: tuple[dict | None, dict] | None = None, intro: list[str] | None = None,
                 extra: list[str] | None = None) -> str:
    """baseline (T10): (النضيفة، الكل) لموديل T06 على نفس الصور وبنفس الحدّين، للمقارنة.
    intro (T10c): بيحل محل المقدمة القديمة (T10 الجزء الأول). extra: أجزاء بتتحط بعد الملخص."""
    r = clean or everything  # الحدّين اتحسبوا من دي
    sets = [("النضيفة", clean), ("كل صور المراجعة", everything)] if clean else [("كل صور المراجعة", everything)]

    def row(label, key, total="notes"):
        return [label] + [count(s[key], s[total]) for _, s in sets]

    lines = [
        *(intro or [
        "# نتايج موديل الفلوس (T10، الجزء الأول)",
        "",
        "> **أرقام مبدئية.** محسوبة على صور **المراجعة (val)** بس من الداتا الجاهزة (Kaggle وRoboflow وEgyCurrency)،",
        "> لأن صور الاختبار من تصويرنا بتيجي في الجزء التاني من T10. والحدّين اتختاروا من نفس الصور دي، فالأرقام الحقيقية غالبًا أوحش شوية.",
        "",
        "> **أصدق من T06:** التقسيم بقى بالبصمة من **جوه مربع الورقة**، فنفس الورقة متركّبة على خلفيتين بتروح قسم واحد، والمراجعة",
        "> مابقتش شبه التدريب. بس البصمة بتمسك اللي شبه بعض أوي بس، ولسه دي مش صور اختبار بتاعتنا.",
        "",
        "**حدود معروفة:**",
        "- **العشرين البلاستيك لسه ضعيف:** الداتا الجديدة غالبًا مفيهاش 20 بلاستيك، فصوره من Roboflow بس (وبتتكرر في التدريب عشان تاخد وزن أكبر). بيتحسن بصورنا في الجزء التاني.",
        "- الفكة والجنيه متشالين لحد الجزء التاني، وأي صورة فيها عملة اتشالت.",
        "- داتا Kaggle رخصتها مش محددة: مستخدمة لمشروع التخرج بس (`DATA_SOURCES.md`).",
        "",
        ]),
        "**صور المراجعة النضيفة:** صور المراجعة اللي مفيش ولا ورقة فيها شبه أي ورقة في التدريب. البصمة بتتعمل من **جوه مربع الورقة**",
        "بس، فنفس الورقة على خلفية تانية بتتمسك. الحدّين بيتحسبوا منها لأنها أقرب للحقيقة.",
        "",
        *table(
            ["", "الصور", "الورق"],
            [[name, s["images"], s["notes"]] for name, s in sets],
        ),
        "",
    ]
    if not clean:
        lines += ["⚠ **مفيش ولا ورقة نضيفة:** كل صور المراجعة فيها ورق شبه التدريب، فالحدّين اتحسبوا من كل الصور ومايتعتمدوش.", ""]
    lines += [
        "## الحدّين المقترحين" + (" (من الصور النضيفة)" if clean else ""),
        "",
        f"- **الحد العالي: {r['high']:.2f}** = أقل حد «غلط وهو واثق» عنده مش أكتر من "
        f"{pct(settings['max_confident_wrong'])} من الورق (النسبة دي قرار صاحب المشروع، قرار 5)."
        + ("" if r["high_found"] else " ⚠ مفيش حد بيحقق النسبة دي: الموديل محتاج داتا أو تدريب أكتر."),
        f"- **الحد الواطي: {r['low']:.2f}** = **اقتراح، مش قاعدة من التحليل:** بننزل من الحد العالي شريحة شريحة (عرضها "
        f"{settings['threshold_step']})، ونقف عند أول شريحة الموديل فيها صح أقل من {pct(settings['min_band_accuracy'])}. "
        "تحت الحد الواطي الموديل غالبًا غلطان، فمش هنسأل Gemini.",
        f"- **الحد العالي المؤقت (اللي في التطبيق): {r['temporary_high']:.2f}** = الأعلى من {settings['temporary_high']:.2f} والحد المقترح. "
        "**مؤقت لحد صور الاختبار بتاعتنا (الجزء التاني من T10).** متحفّظ عشان الأرقام دي غالبًا أحلى من الحقيقة: "
        "«مش متأكد» أكتر أأمن للكفيف من رقم غلط.",
        "",
        "## الملخص",
        "",
        *table(
            ["المقياس"] + [name for name, _ in sets],
            [
                row(f"رقم غلط وهو واثق (عند {r['high']:.2f})", "confident_wrong"),
                row("… منهم مربع على حاجة مش فلوس (background)", "confident_wrong_background"),
                row(f"«مش متأكد» من غير نت (عند {r['high']:.2f})", "unsure"),
                row(f"رقم غلط وهو واثق (عند المؤقت {r['temporary_high']:.2f})", "temporary_confident_wrong"),
                row(f"«مش متأكد» من غير نت (عند المؤقت {r['temporary_high']:.2f})", "temporary_unsure"),
                ["الدقة (أول توقّع، من غير حد)"] + [pct(s["accuracy"]) for _, s in sets],
            ],
        ),
        "",
        "**الدقة و«غلط وهو واثق» مش نفس الحاجة:** الدقة بتتحسب على الورق الحقيقي بس (أول توقّع لكل ورقة). "
        "«غلط وهو واثق» بيحسب كمان المربعات اللي الموديل رسمها على حاجة مش فلوس (صف `background` في جدول الغلطات)، "
        "عشان التطبيق كان هيقول عليها رقم. فممكن الدقة تبقى 100% وفيه غلطات واثقة.",
        "",
    ]
    lines += extra or []
    if baseline:  # نفس مجموعة الصور للاتنين: النضيفة لو موجودة
        lines += comparison(clean, baseline[0]) if clean and baseline[0] else comparison(everything, baseline[1])
    for name, s in sets:
        lines += details(f"تفاصيل: {name}", s)
    text = "\n".join(lines)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="utf-8")
    return text


def main(argv=None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--predictions", type=Path, required=True)
    p.add_argument("--baseline", type=Path, help="T10: predictions.csv لموديل T06 على نفس الصور (للمقارنة)")
    p.add_argument("--manifest", type=Path, help="T10c: manifest.csv بتاع الداتا، عشان جدول صورنا لوحدها والداتا الجاهزة لوحدها")
    p.add_argument("--out", type=Path, default=MODEL_DIR / "reports" / "metrics.md")
    p.add_argument("--config", type=Path, default=MODEL_DIR / "data_config.yaml")
    args = p.parse_args(argv)
    settings = load_settings(args.config)
    rows = read_predictions(args.predictions)
    if not any(map(is_note, rows)):
        print("✗ مفيش ولا ورقة في predictions.csv")
        return 1
    clean, everything = evaluate_both(rows, settings)
    baseline = evaluate_baseline(read_predictions(args.baseline), clean or everything, settings) if args.baseline else None
    extra = by_source_section(rows, sources_from_manifest(args.manifest), settings, clean or everything) if args.manifest else None
    print(write_report(clean, everything, settings, args.out, baseline, extra=extra))
    print(f"✓ اتكتب {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
