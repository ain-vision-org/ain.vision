"""قراية المصادر (YOLO أو Pascal VOC) وتحويلها لشكل واحد.

كل مصدر فولدر: Roboflow (تصدير YOLO)، وKaggle (YOLO أو VOC XML)، وصورنا (تصدير YOLO من Roboflow).
الصور مابتتعدّلش هنا؛ بنقرا مقاسها وصورة مصغّرة للبصمة بس.
"""

from __future__ import annotations

import re
import xml.etree.ElementTree as ET
from collections import Counter
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

import numpy as np
import yaml
from PIL import Image, UnidentifiedImageError

from .config import SOURCES, ClassTable, ConfigError, DataConfig, Mapping, normalize_name

THUMB = 32  # مقاس الصورة المصغّرة اللي البصمة بتتعمل منها

NAMES_FILES = ("data.yaml", "data.yml")
NAMES_TXT = ("classes.txt", "obj.names", "_darknet.labels", "_classes.txt")

# Roboflow بيسمّي النسخ: <الاسم الأصلي>_<الامتداد>.rf.<hash>
_RF_STEM = re.compile(r"^(?P<orig>.+)_(?:jpe?g|png|bmp|webp)\.rf\.[0-9a-z]+$", re.IGNORECASE)
_OURS_STEM = re.compile(r"^n(?P<note>\d+)_(?P<date>\d{8})(?:_(?P<rest>.*))?$", re.IGNORECASE)

# أنواع المشاكل (بتطلع في التقرير)
NO_LABEL = "no_label"
BAD_IMAGE = "bad_image"
BAD_LABEL = "bad_label"
BOX_DROPPED = "box_dropped"
BOX_CLIPPED = "box_clipped"
IGNORED_IMAGE = "ignored_image"
OURS_NAME = "ours_name"
OURS_WORD = "ours_word"

PROBLEM_LABELS = {
    NO_LABEL: "صورة مالهاش ملف مربعات (اتشالت)",
    BAD_IMAGE: "صورة بايظة أو مش بتتفتح (اتشالت)",
    BAD_LABEL: "ملف مربعات فيه سطر غلط (الصورة اتشالت)",
    BOX_DROPPED: "مربع صغير أوي أو برّه الصورة (المربع اتشال)",
    BOX_CLIPPED: "مربع خارج من حدود الصورة (اتقصّ على الحدود)",
    IGNORED_IMAGE: "صورة فيها اسم من ignore (اتشالت)",
    OURS_NAME: "صورة من صورنا اسمها مش بالشكل N<رقم>_<تاريخ> (مش هتروح الاختبار)",
    OURS_WORD: "كلمة ظرف مش معروفة في اسم صورة من صورنا",
}


@dataclass(frozen=True)
class Problem:
    kind: str
    path: str
    detail: str = ""


@dataclass
class RawBox:
    name: str
    xc: float
    yc: float
    w: float
    h: float


@dataclass
class RawImage:
    source: str
    root_label: str
    path: Path
    rel: str
    width: int
    height: int
    thumb: np.ndarray
    boxes: list[RawBox]

    @property
    def key(self) -> str:
        return f"{self.root_label}/{self.rel}"


@dataclass
class Box:
    class_id: str
    side: str
    xc: float
    yc: float
    w: float
    h: float


@dataclass
class Item:
    key: str
    source: str
    root_label: str
    path: Path
    rel: str
    boxes: list[Box]
    thumb: np.ndarray
    origin: str | None = None  # الأصل في Roboflow (نسخ نفس الصورة)
    note_id: str | None = None  # رقم الورقة (صورنا بس)
    date: str | None = None  # يوم التصوير YYYYMMDD (صورنا بس)
    conditions: list[tuple[str, str]] = field(default_factory=list)  # (نوع الظرف، الكلمة)

    @property
    def class_ids(self) -> set[str]:
        return {b.class_id for b in self.boxes}


def origin_stem(stem: str) -> str | None:
    """'IMG_12_jpg.rf.ab12' -> 'img_12'. لو مش اسم Roboflow: None."""
    m = _RF_STEM.match(stem)
    return m.group("orig").lower() if m else None


def parse_ours_name(stem: str, cfg: DataConfig):
    """بيرجّع (رقم الورقة، التاريخ، الظروف، الكلمات اللي مش معروفة)، أو None لو الاسم مش بالشكل."""
    m = _OURS_STEM.match(stem)
    if not m:
        return None
    try:
        datetime.strptime(m.group("date"), "%Y%m%d")
    except ValueError:
        return None
    conditions, unknown = [], []
    for word in (m.group("rest") or "").lower().split("_"):
        if not word or word.isdigit():
            continue
        if word.startswith("ph-") and len(word) > 3:
            conditions.append(("phone", word[3:]))
        elif word in cfg.condition_words:
            conditions.append((cfg.condition_words[word][0], word))
        else:
            unknown.append(word)
    return str(int(m.group("note"))), m.group("date"), conditions, unknown


def _find_names(root: Path) -> list[str] | None:
    for pattern in NAMES_FILES:
        found = sorted(root.rglob(pattern), key=lambda p: (len(p.parts), str(p)))
        if found:
            data = yaml.safe_load(found[0].read_text(encoding="utf-8")) or {}
            names = data.get("names")
            if isinstance(names, dict):
                return [str(names[k]) for k in sorted(names, key=int)]
            if isinstance(names, list):
                return [str(n) for n in names]
    for pattern in NAMES_TXT:
        found = sorted(root.rglob(pattern), key=lambda p: (len(p.parts), str(p)))
        if found:
            lines = found[0].read_text(encoding="utf-8").splitlines()
            return [line.strip() for line in lines if line.strip()]
    return None


def _yolo_label_path(img: Path) -> Path | None:
    parts = list(img.parts)
    for i in range(len(parts) - 2, -1, -1):
        if parts[i].lower() == "images":
            candidate = Path(*parts[:i], "labels", *parts[i + 1 :]).with_suffix(".txt")
            if candidate.is_file():
                return candidate
            break
    same_dir = img.with_suffix(".txt")
    return same_dir if same_dir.is_file() else None


def _read_yolo(label: Path, names: list[str]) -> list[RawBox]:
    boxes = []
    for n, line in enumerate(label.read_text(encoding="utf-8").splitlines(), 1):
        tokens = line.split()
        if not tokens:
            continue
        try:
            idx = int(tokens[0])
            values = [float(t) for t in tokens[1:]]
        except ValueError as exc:
            raise ValueError(f"سطر {n}: {line!r}") from exc
        if not 0 <= idx < len(names):
            raise ValueError(f"سطر {n}: رقم فئة {idx} مش في ملف الأسامي")
        if len(values) == 4:
            xc, yc, w, h = values
        elif len(values) >= 6 and len(values) % 2 == 0:  # polygon (segmentation) -> مربع
            xs, ys = values[0::2], values[1::2]
            xc, yc = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
            w, h = max(xs) - min(xs), max(ys) - min(ys)
        else:
            raise ValueError(f"سطر {n}: عدد أرقام غلط")
        boxes.append(RawBox(names[idx], xc, yc, w, h))
    return boxes


def _read_voc(xml_path: Path, width: int, height: int) -> list[RawBox]:
    try:
        root = ET.parse(xml_path).getroot()
    except ET.ParseError as exc:
        raise ValueError(str(exc)) from exc
    boxes = []
    for obj in root.iter("object"):
        name = (obj.findtext("name") or "").strip()
        bb = obj.find("bndbox")
        if not name or bb is None:
            raise ValueError("object من غير name أو bndbox")
        try:
            x1, y1, x2, y2 = (float(bb.findtext(k)) for k in ("xmin", "ymin", "xmax", "ymax"))
        except (TypeError, ValueError) as exc:
            raise ValueError("أرقام bndbox غلط") from exc
        boxes.append(
            RawBox(name, (x1 + x2) / 2 / width, (y1 + y2) / 2 / height, (x2 - x1) / width, (y2 - y1) / height)
        )
    return boxes


def _open(path: Path) -> tuple[int, int, np.ndarray]:
    with Image.open(path) as img:
        width, height = img.size
        img.draft("L", (THUMB * 2, THUMB * 2))  # أسرع للـ JPEG الكبيرة
        thumb = np.asarray(img.convert("L").resize((THUMB, THUMB), Image.BILINEAR), dtype=np.uint8)
    return width, height, thumb


def scan_source(source: str, root: Path, root_label: str, cfg: DataConfig) -> tuple[list[RawImage], list[Problem]]:
    root = Path(root)
    if not root.is_dir():
        raise ConfigError(f"الفولدر مش موجود: {root}")
    images = sorted(p for p in root.rglob("*") if p.is_file() and p.suffix.lower() in cfg.image_extensions)
    xml_by_stem: dict[str, list[Path]] = {}
    for x in root.rglob("*.xml"):
        xml_by_stem.setdefault(x.stem.lower(), []).append(x)
    names: list[str] | None = None
    names_loaded = False

    out: list[RawImage] = []
    problems: list[Problem] = []
    for img in images:
        rel = img.relative_to(root).as_posix()
        yolo = _yolo_label_path(img)
        xml_candidates = [x for x in xml_by_stem.get(img.stem.lower(), []) if x.parent == img.parent]
        xml_candidates = xml_candidates or xml_by_stem.get(img.stem.lower(), [])
        if yolo is None and len(xml_candidates) != 1:
            problems.append(Problem(NO_LABEL, f"{root_label}/{rel}"))
            continue
        try:
            width, height, thumb = _open(img)
        except (UnidentifiedImageError, OSError, ValueError) as exc:
            problems.append(Problem(BAD_IMAGE, f"{root_label}/{rel}", str(exc)))
            continue
        try:
            if yolo is not None:
                if not names_loaded:
                    names, names_loaded = _find_names(root), True
                if names is None:
                    raise ConfigError(f"{root}: فيه مربعات YOLO ومفيش data.yaml ولا classes.txt بالأسامي")
                boxes = _read_yolo(yolo, names)
            else:
                boxes = _read_voc(xml_candidates[0], width, height)
        except ValueError as exc:
            problems.append(Problem(BAD_LABEL, f"{root_label}/{rel}", str(exc)))
            continue
        out.append(RawImage(source, root_label, img, rel, width, height, thumb, boxes))
    return out, problems


def name_inventory(raws: list[RawImage], table: ClassTable) -> list[dict]:
    """كل اسم أصلي في كل مصدر: عدده، واتربط بإيه."""
    counts = Counter((r.source, b.name) for r in raws for b in r.boxes)
    rows = []
    order = {s: i for i, s in enumerate(SOURCES)}
    for (source, name), count in sorted(counts.items(), key=lambda kv: (order[kv[0][0]], normalize_name(kv[0][1]))):
        mapping = table.resolve(source, name)
        rows.append({"source": source, "name": name, "count": count, "mapping": mapping})
    return rows


def _clip(box: RawBox, min_size: float) -> tuple[tuple[float, float, float, float] | None, bool]:
    x1, y1 = box.xc - box.w / 2, box.yc - box.h / 2
    x2, y2 = box.xc + box.w / 2, box.yc + box.h / 2
    cx1, cy1, cx2, cy2 = (min(max(v, 0.0), 1.0) for v in (x1, y1, x2, y2))
    clipped = (cx1, cy1, cx2, cy2) != (x1, y1, x2, y2)
    w, h = cx2 - cx1, cy2 - cy1
    if w < min_size or h < min_size:
        return None, clipped
    return ((cx1 + cx2) / 2, (cy1 + cy2) / 2, w, h), clipped


def to_items(raws: list[RawImage], table: ClassTable, cfg: DataConfig) -> tuple[list[Item], list[Problem]]:
    """بيربط الأسامي بفئاتنا. لازم name_inventory يكون اتراجع قبلها (مفيش اسم مش معروف)."""
    items, problems = [], []
    for raw in raws:
        mappings: list[Mapping] = []
        for b in raw.boxes:
            m = table.resolve(raw.source, b.name)
            if m is None:
                raise ConfigError(f"اسم مش في classes.yaml: {raw.source} '{b.name}'")
            mappings.append(m)
        if any(m.ignored for m in mappings):
            problems.append(Problem(IGNORED_IMAGE, raw.key))
            continue
        boxes = []
        for b, m in zip(raw.boxes, mappings):
            coords, clipped = _clip(b, cfg.min_box_size)
            if coords is None:
                problems.append(Problem(BOX_DROPPED, raw.key, b.name))
                continue
            if clipped:
                problems.append(Problem(BOX_CLIPPED, raw.key, b.name))
            boxes.append(Box(m.class_id, m.side, *coords))
        stem = Path(raw.rel).stem
        orig = origin_stem(stem)
        item = Item(
            key=raw.key,
            source=raw.source,
            root_label=raw.root_label,
            path=raw.path,
            rel=raw.rel,
            boxes=boxes,
            thumb=raw.thumb,
            origin=f"{raw.root_label}:{orig}" if orig else None,
        )
        if raw.source == "ours":
            parsed = parse_ours_name(orig or stem, cfg)
            if parsed is None:
                problems.append(Problem(OURS_NAME, raw.key))
            else:
                item.note_id, item.date, item.conditions, unknown = parsed
                for word in unknown:
                    problems.append(Problem(OURS_WORD, raw.key, word))
        items.append(item)
    return items, problems
