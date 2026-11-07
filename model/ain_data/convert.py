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
from PIL import Image, ImageOps, UnidentifiedImageError

from .config import ClassTable, ConfigError, DataConfig, Mapping, normalize_name
from .dedup import THUMB, note_thumb

GRAY_MAX = 320  # أكبر ضلع للنسخة الرمادي اللي بنقص منها الورق للبصمة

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
EXIF_ROTATED = "exif_rotated"
EXIF_UNSURE = "exif_unsure"

PROBLEM_LABELS = {
    NO_LABEL: "صورة مالهاش ملف مربعات (اتشالت)",
    BAD_IMAGE: "صورة بايظة أو مش بتتفتح (اتشالت)",
    BAD_LABEL: "ملف مربعات فيه سطر غلط (الصورة اتشالت)",
    BOX_DROPPED: "مربع صغير أوي أو برّه الصورة (المربع اتشال)",
    BOX_CLIPPED: "مربع خارج من حدود الصورة (اتقصّ على الحدود)",
    IGNORED_IMAGE: "صورة فيها اسم من ignore (اتشالت)",
    OURS_NAME: "صورة من صورنا اسمها مش بالشكل N<رقم>_<تاريخ> (مش هتروح الاختبار)",
    OURS_WORD: "كلمة ظرف مش معروفة في اسم صورة من صورنا",
    EXIF_ROTATED: "صورة ملفوفة بالـ EXIF ومربعات VOC بتاعتها على الصورة الخام (اتشالت)",
    EXIF_UNSURE: "صورة ملفوفة بالـ EXIF (اتسابت؛ بص على مربعاتها)",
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
    note_thumbs: list[np.ndarray | None] = field(default_factory=list)  # لكل مربع في boxes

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
    note_thumbs: list[np.ndarray] = field(default_factory=list)  # جوه كل مربع (من غير الصغيرة أوي)
    origin: str | None = None  # الأصل في Roboflow (نسخ نفس الصورة)
    note_id: str | None = None  # رقم الورقة (صورنا بس)
    date: str | None = None  # يوم التصوير YYYYMMDD (صورنا بس)
    conditions: list[tuple[str, str]] = field(default_factory=list)  # (نوع الظرف، الكلمة)
    forced_test: bool = False  # T10b: من فولدر الاختبار على Drive (الكلمة test في الاسم)
    date_guessed: bool = False  # T10b: التاريخ من تاريخ الملف على Drive (dateguess)، فمش بيتحسب في «يوم اختبار»

    @property
    def class_ids(self) -> set[str]:
        return {b.class_id for b in self.boxes}


def origin_stem(stem: str) -> str | None:
    """'IMG_12_jpg.rf.ab12' -> 'img_12'. لو مش اسم Roboflow: None."""
    m = _RF_STEM.match(stem)
    return m.group("orig").lower() if m else None


TEST_WORD = "test"  # T10b: الصورة من فولدر الاختبار على Drive
DATEGUESS_WORD = "dateguess"  # T10b: التاريخ مش مضمون (من تاريخ الملف على Drive)


def parse_ours_name(stem: str, cfg: DataConfig):
    """بيرجّع (رقم الورقة، التاريخ، الظروف، الكلمات اللي مش معروفة، اختبار؟، التاريخ مش مضمون؟)،
    أو None لو الاسم مش بالشكل."""
    m = _OURS_STEM.match(stem)
    if not m:
        return None
    try:
        datetime.strptime(m.group("date"), "%Y%m%d")
    except ValueError:
        return None
    conditions, unknown, test, guessed = [], [], False, False
    for word in (m.group("rest") or "").lower().split("_"):
        if not word or word.isdigit():
            continue
        if word == TEST_WORD:
            test = True
        elif word == DATEGUESS_WORD:
            guessed = True
        elif word.startswith("ph-") and len(word) > 3:
            conditions.append(("phone", word[3:]))
        elif word in cfg.condition_words:
            conditions.append((cfg.condition_words[word][0], word))
        else:
            unknown.append(word)
    return str(int(m.group("note"))), m.group("date"), conditions, unknown, test, guessed


def _read_names(path: Path) -> list[str] | None:
    text = path.read_text(encoding="utf-8")
    if path.suffix in (".yaml", ".yml"):
        data = yaml.safe_load(text) or {}
        names = data.get("names") if isinstance(data, dict) else None
        if isinstance(names, dict):
            return [str(names[k]) for k in sorted(names, key=int)]
        return [str(n) for n in names] if isinstance(names, list) else None
    return [line.strip() for line in text.splitlines() if line.strip()]


def _find_names(root: Path) -> list[str] | None:
    """ملف أسامي YOLO. لو فيه أكتر من ملف بأسامي مختلفة (كذا داتا جوه بعض)، الأرقام ممكن تتربط غلط: ConfigError."""
    for patterns in (NAMES_FILES, NAMES_TXT):
        found = sorted((p for pattern in patterns for p in root.rglob(pattern)), key=lambda p: (len(p.parts), str(p)))
        try:
            lists = [names for names in (_read_names(p) for p in found) if names]
        except (yaml.YAMLError, ValueError, OSError) as exc:  # ValueError: يشمل UnicodeDecodeError ومفاتيح مش أرقام
            raise ConfigError(f"{root}: ملف الأسامي بايظ ({type(exc).__name__})") from exc
        if lists:
            if any(names != lists[0] for names in lists):
                raise ConfigError(f"{root}: فيه أكتر من ملف أسامي بأسامي مختلفة، فمش عارفين الأرقام معناها إيه")
            return lists[0]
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


def _voc_size(root) -> tuple[int, int] | None:
    try:
        return int(float(root.findtext("size/width"))), int(float(root.findtext("size/height")))
    except (TypeError, ValueError):
        return None


def _read_voc(xml_path: Path, opened: "_Opened") -> tuple[list[RawBox], str | None]:
    """المربعات، ومشكلة EXIF لو فيه. ultralytics بيفتح الصورة بعد ما يلفّها بالـ EXIF،
    فالمربعات لازم تبقى على الصورة الملفوفة."""
    try:
        root = ET.parse(xml_path).getroot()
    except ET.ParseError as exc:
        raise ValueError(str(exc)) from exc
    width, height = opened.width, opened.height
    if opened.rotated:
        xml_size = _voc_size(root)
        # مربعات على الصورة الملفوفة: ينفع نعرف بس لو الطول والعرض اتبدلوا وملف XML مكتوب فيه المقاس الملفوف
        if xml_size is None or xml_size != (width, height) or (width, height) == opened.raw_size:
            return [], EXIF_ROTATED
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
    return boxes, None


@dataclass
class _Opened:
    width: int  # بعد اللفّ بالـ EXIF (زي ما ultralytics بيشوفها)
    height: int
    raw_size: tuple[int, int]
    rotated: bool  # فيه EXIF orientation غير 1
    thumb: np.ndarray
    gray: Image.Image  # رمادي ملفوف بالـ EXIF، أكبر ضلع GRAY_MAX (للبصمة من جوه المربعات)


def _open(path: Path) -> _Opened:
    with Image.open(path) as img:
        raw_size = img.size
        orientation = img.getexif().get(0x0112, 1)
        rotated = orientation not in (1, None)
        width, height = (raw_size[1], raw_size[0]) if orientation in (5, 6, 7, 8) else raw_size
        img.draft("L", (GRAY_MAX, GRAY_MAX))  # أسرع للـ JPEG الكبيرة
        small = ImageOps.exif_transpose(img.convert("L")) if rotated else img.convert("L")
        small.thumbnail((GRAY_MAX, GRAY_MAX), Image.BILINEAR)
        thumb = np.asarray(small.resize((THUMB, THUMB), Image.BILINEAR), dtype=np.uint8)
    return _Opened(width, height, raw_size, rotated, thumb, small)


def _nearest_xml(img: Path, candidates: list[Path]) -> Path | None:
    """ملف XML بنفس الاسم وفولدره أقرب لفولدر الصورة. لو فيه تعادل: None."""
    if not candidates:
        return None

    def shared(x: Path) -> int:
        n = 0
        for a, b in zip(img.parent.parts, x.parent.parts):
            if a != b:
                break
            n += 1
        return n

    scores = sorted(((shared(x), x) for x in candidates), reverse=True)
    if len(scores) > 1 and scores[0][0] == scores[1][0]:
        return None
    return scores[0][1]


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
        xml = None if yolo is not None else _nearest_xml(img, xml_by_stem.get(img.stem.lower(), []))
        if yolo is None and xml is None:
            problems.append(Problem(NO_LABEL, f"{root_label}/{rel}"))
            continue
        try:
            opened = _open(img)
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
                if opened.rotated:  # YOLO نسب، فمانقدرش نعرف اتعملت على أنهي اتجاه
                    problems.append(Problem(EXIF_UNSURE, f"{root_label}/{rel}"))
            else:
                boxes, exif_problem = _read_voc(xml, opened)
                if exif_problem:
                    problems.append(Problem(exif_problem, f"{root_label}/{rel}"))
                    continue
        except ValueError as exc:
            problems.append(Problem(BAD_LABEL, f"{root_label}/{rel}", str(exc)))
            continue
        notes = [note_thumb(opened.gray, b.xc, b.yc, b.w, b.h) for b in boxes]
        out.append(RawImage(source, root_label, img, rel, opened.width, opened.height, opened.thumb, boxes, notes))
    return out, problems


def name_inventory(raws: list[RawImage], table: ClassTable, sources: list[str] | None = None) -> list[dict]:
    """كل اسم أصلي في كل مصدر: عدده، واتربط بإيه. sources: ترتيب المصادر في الجدول (القوي الأول)."""
    counts = Counter((r.source, b.name) for r in raws for b in r.boxes)
    rows = []
    order = {s: i for i, s in enumerate(sources or sorted({r.source for r in raws}))}
    for (source, name), count in sorted(counts.items(), key=lambda kv: (order.get(kv[0][0], len(order)), normalize_name(kv[0][1]))):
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
        boxes, notes = [], []
        note_thumbs = raw.note_thumbs or [None] * len(raw.boxes)
        for b, m, note in zip(raw.boxes, mappings, note_thumbs):
            coords, clipped = _clip(b, cfg.min_box_size)
            if coords is None:
                problems.append(Problem(BOX_DROPPED, raw.key, b.name))
                continue
            if clipped:
                problems.append(Problem(BOX_CLIPPED, raw.key, b.name))
            boxes.append(Box(m.class_id, m.side, *coords))
            if note is not None:
                notes.append(note)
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
            note_thumbs=notes,
            origin=f"{raw.root_label}:{orig}" if orig else None,
        )
        if raw.source == "ours":
            parsed = parse_ours_name(orig or stem, cfg)
            if parsed is None:
                problems.append(Problem(OURS_NAME, raw.key))
            else:
                item.note_id, item.date, item.conditions, unknown, item.forced_test, item.date_guessed = parsed
                for word in unknown:
                    problems.append(Problem(OURS_WORD, raw.key, word))
        items.append(item)
    return items, problems
