#!/usr/bin/env python3
"""تقييم موديل الفلوس (T06): بيقرا predictions.csv ويكتب reports/metrics.md.

predictions.csv (النوت بوك بيكتبه): سطر لكل ورقة، فيه image,true_class,pred_class,confidence,clean.
  - ورقة الموديل ماشافهاش: pred_class = none و confidence = 0  (بتتحسب «مش متأكد»)
  - مربع الموديل رسمه على حاجة مش فلوس: true_class = background  (بيتحسب غلط لو فوق الحد العالي)
  - clean = 1: صورة مراجعة «نضيفة»، مفيش ولا ورقة فيها شبه ورقة في التدريب. الحدّين بيتحسبوا منها.

الاستخدام (من فولدر model/):
  python evaluate.py --predictions runs/predictions.csv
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
    بيرجّع [(true_class, pred_class, confidence)].
    """
    rows = []
    free = list(range(len(truth)))  # الورق اللي لسه ماتربطش
    for cls, conf, box in sorted(preds, key=lambda p: -p[1]):
        best = max(free, key=lambda i: iou(truth[i][1], box), default=None)
        if best is not None and iou(truth[best][1], box) >= iou_min:
            free.remove(best)
            rows.append((truth[best][0], cls, conf))
        else:
            rows.append((BACKGROUND, cls, conf))
    rows += [(truth[i][0], NONE, 0.0) for i in free]
    return rows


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
    }


def evaluate_both(rows, settings: dict) -> tuple[dict | None, dict]:
    """(النضيفة، الكل). الحدّين من النضيفة؛ لو مفيش ورق نضيف (None) بيتحسبوا من الكل."""
    clean_rows = [r for r in rows if str(r.get("clean", "1")) == "1"]
    clean = evaluate(clean_rows, settings) if any(map(is_note, clean_rows)) else None
    chosen = clean or evaluate(rows, settings)
    everything = evaluate(rows, settings, (chosen["high"], chosen["high_found"], chosen["low"]))
    return clean, everything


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
    ]


def write_report(clean: dict | None, everything: dict, settings: dict, out: Path) -> str:
    r = clean or everything  # الحدّين اتحسبوا من دي
    sets = [("النضيفة", clean), ("كل صور المراجعة", everything)] if clean else [("كل صور المراجعة", everything)]

    def row(label, key, total="notes"):
        return [label] + [count(s[key], s[total]) for _, s in sets]

    lines = [
        "# نتايج موديل الفلوس (T06)",
        "",
        "> **أرقام مبدئية.** محسوبة على صور **المراجعة (val)** بس من داتا Kaggle وRoboflow، لأن مفيش صور اختبار",
        "> من تصويرنا لحد T10. والحدّين اتختاروا من نفس الصور دي، فالأرقام الحقيقية غالبًا أوحش شوية.",
        "",
        "> ⚠ **وغالبًا الأرقام دي أحلى بكتير من الحقيقة:** صور Kaggle، وصور Roboflow اللي أساميها `5Egp`…`200Egp`، شكلها نفس",
        "> صور الورق متركّبة على خلفيات مختلفة. التقسيم بتاعنا بيجمع الصور المتطابقة أو الشبه بعض **كصورة كاملة**، مش نفس الورقة",
        "> على خلفية تانية، فالمراجعة غالبًا شبه التدريب. ماتعتمدش الأرقام دي ولا الحدّين لحد ما نختبر على صورنا (T10).",
        "",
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
        f"- **الحد العالي المؤقت لـ T07: {r['temporary_high']:.2f}** = الأعلى من {settings['temporary_high']:.2f} والحد المقترح. "
        "**مؤقت لحد T10، وصاحب المشروع بيوافق عليه في T07.** متحفّظ عشان الأرقام دي غالبًا أحلى من الحقيقة: "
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
    for name, s in sets:
        lines += details(f"تفاصيل: {name}", s)
    text = "\n".join(lines)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="utf-8")
    return text


def main(argv=None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--predictions", type=Path, required=True)
    p.add_argument("--out", type=Path, default=MODEL_DIR / "reports" / "metrics.md")
    p.add_argument("--config", type=Path, default=MODEL_DIR / "data_config.yaml")
    args = p.parse_args(argv)
    settings = load_settings(args.config)
    rows = read_predictions(args.predictions)
    if not any(map(is_note, rows)):
        print("✗ مفيش ولا ورقة في predictions.csv")
        return 1
    clean, everything = evaluate_both(rows, settings)
    print(write_report(clean, everything, settings, args.out))
    print(f"✓ اتكتب {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
