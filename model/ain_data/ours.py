"""T10b: صورنا وفيديوهاتنا من Google Drive لحد ما تبقى داتا YOLO.

فولدر «تصوير الفلوس» على Drive:
    صور/<فولدر الفئة>/...      فيديو/<فولدر الفئة>/...      test - اختبار/<فولدر الفئة>/...
فولدر الفئة اسمه بيبدأ بالـ id بتاعها في classes.yaml وبعده « - » وأي كلام (مثلًا "egp50_paper - 50 جنيه").
وفيه كمان "mixed - مجمع" (كذا ورقة)، و"coins - فكة" (متأجّلة)، و"not_egp - مش مصري" (فئة عادية).

الخطوات (كل خطوة دالة لوحدها عشان تتختبر من غير Colab):
1. scan_drive: كل صورة وفيديو، وفئته من اسم الفولدر، وهل هو اختبار.
2. normalize_image / iter_video_frames + select_frames: الصورة مظبوطة الاتجاه، ومصغّرة، ومن غير EXIF
   (المكان GPS واسم الموبايل مابيترفعوش). من الفيديو: صورة كل شوية، من غير المهزوز والمتكرر.
3. decide: موديلنا بيرسم المربع، والفئة من اسم الفولدر. اللي مش واضح بيروح Roboflow للمراجعة.
4. write_yolo / voc_xml: الصور الواضحة بتتكتب YOLO على طول، واللي محتاجة مراجعة بتترفع لـ Roboflow بمربعاتها.

اسم كل صورة طالعة: N<رقم الملف>_<YYYYMMDD>[_dateguess][_test][_coins]_<رقم>.jpg، وده الشكل اللي
prepare_data.py بيفهمه لصورنا (رقم الملف = رقم الورقة: كل صور الفيديو الواحد مجموعة واحدة فبتروح قسم واحد).
رقم الملف من محتواه (مش اسمه ولا مكانه)، والرقم الأخير للفيديو هو الثانية × 10، فالاسم مابيتغيرش لو الفولدر
اتغير اسمه أو إعدادات الفيديو اتغيرت. مفيش اسم ولا نوع موبايل في الاسم.
"""

from __future__ import annotations

import csv
import hashlib
import re
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from xml.sax.saxutils import escape

import numpy as np
import yaml
from PIL import Image, ImageOps

from .config import DEFAULT_CONFIG, ConfigError, normalize_name
from .dedup import THUMB, hash_variants, popcount

try:  # صور الآيفون (HEIC). في Colab بيتسطّب في أول النوت بوك
    import pillow_heif

    pillow_heif.register_heif_opener()
    HEIC_SUPPORTED = True
except ImportError:  # pragma: no cover - بيعتمد على اللي متسطّب
    HEIC_SUPPORTED = False

MIXED, COINS, TEST = "mixed", "coins", "test"
TEST_WORD, COINS_WORD = "test", "coins"
DATEGUESS_WORD = "dateguess"  # التاريخ من تاريخ الملف على Drive (غالبًا يوم الرفع، مش يوم التصوير)

AUTO, REVIEW, DEFERRED = "auto", "review", "deferred"
# أسباب المراجعة (بتتكتب tag على Roboflow وفي الجدول)
R_TEST = "test"  # صور الاختبار كلها بتتراجع: لازم مربعاتها تبقى صح 100%
R_ALWAYS = "always"  # فولدر مجمع ومش مصري: الموديل مايعرفش يحدد الفئة لوحده
R_NO_FOLDER_CLASS = "no_class"  # صورة في فولدر الاختبار برّه فولدر فئة
R_NONE = "no_note"  # الموديل مالقاش ورقة
R_MANY = "many_notes"  # الموديل لقى أكتر من ورقة
R_UNSURE = "not_sure"  # الموديل لقى ورقة بس مش واثق
R_VALUE = "other_value"  # الموديل قال قيمة غير اسم الفولدر
REASONS_AR = {
    R_TEST: "صورة اختبار (كلها بتتراجع)",
    R_ALWAYS: "فولدر مجمع أو مش مصري (كلها بتتراجع)",
    R_NO_FOLDER_CLASS: "في فولدر الاختبار برّه فولدر فئة",
    R_NONE: "الموديل مالقاش ورقة",
    R_MANY: "الموديل لقى أكتر من ورقة",
    R_UNSURE: "الموديل مش واثق",
    R_VALUE: "الموديل قال قيمة غير اسم الفولدر",
}

_FOLDER = re.compile(r"^\s*([A-Za-z0-9_]+)\s*(?:-|$)")
_DATE_IN_NAME = re.compile(r"(?<!\d)(20\d{2})(\d{2})(\d{2})")
_EXIF_DATE = re.compile(r"^(\d{4}):(\d{2}):(\d{2})")


@dataclass(frozen=True)
class OursConfig:
    image_extensions: tuple[str, ...]
    video_extensions: tuple[str, ...]
    max_side: int
    jpeg_quality: int
    frame_every_s: float
    min_sharpness: float
    frame_dup_distance: int
    max_frames_per_video: int
    max_video_seconds: float
    min_conf: float
    accept_conf: float
    review_always: tuple[str, ...]
    deferred: tuple[str, ...]
    test_min_per_class: int


def load_ours_config(path: Path = DEFAULT_CONFIG) -> OursConfig:
    data = (yaml.safe_load(Path(path).read_text(encoding="utf-8")) or {}).get("ours_drive")
    if not data:
        raise ConfigError(f"{path}: قسم ours_drive ناقص")
    try:
        cfg = OursConfig(
            image_extensions=tuple(e.lower() for e in data["image_extensions"]),
            video_extensions=tuple(e.lower() for e in data["video_extensions"]),
            max_side=int(data["max_side"]),
            jpeg_quality=int(data["jpeg_quality"]),
            frame_every_s=float(data["video"]["every_s"]),
            min_sharpness=float(data["video"]["min_sharpness"]),
            frame_dup_distance=int(data["video"]["dup_distance"]),
            max_frames_per_video=int(data["video"]["max_frames"]),
            max_video_seconds=float(data["video"]["max_seconds"]),
            min_conf=float(data["prelabel"]["min_conf"]),
            accept_conf=float(data["prelabel"]["accept_conf"]),
            review_always=tuple(data["review_always"]),
            deferred=tuple(data["deferred"]),
            test_min_per_class=int(data["test_min_per_class"]),
        )
    except (KeyError, TypeError) as exc:
        raise ConfigError(f"{path}: إعداد ناقص في ours_drive {exc}") from exc
    if not 0 < cfg.min_conf <= cfg.accept_conf < 1:
        raise ConfigError(f"{path}: لازم 0 < min_conf <= accept_conf < 1")
    if cfg.frame_every_s <= 0 or cfg.max_frames_per_video < 1 or cfg.max_side < 320:
        raise ConfigError(f"{path}: إعدادات الفيديو أو المقاس غلط")
    return cfg


# ---------- 1. قراية الفولدرات ----------


def folder_kind(name: str, class_ids: list[str]) -> str | None:
    """'egp50_paper - 50 جنيه' -> 'egp50_paper'. 'mixed - مجمع' -> 'mixed'. 'test - اختبار' -> 'test'.
    None لو الاسم مش معروف."""
    m = _FOLDER.match(name)
    if not m:
        return None
    word = m.group(1).lower()
    if word in class_ids or word in (MIXED, COINS, TEST):
        return word
    return None


_GROUP_BYTES = 2 * 1024 * 1024


def file_group(path: Path) -> int:
    """رقم ثابت لكل ملف من محتواه (أول 2 ميجا + الحجم): نفس الملف = نفس الرقم حتى لو اتنقل أو اتغير اسمه،
    عشان الاسم مايتغيرش وRoboflow مايتكررش."""
    h = hashlib.sha1(str(Path(path).stat().st_size).encode())
    with open(path, "rb") as f:
        h.update(f.read(_GROUP_BYTES))
    return int(h.hexdigest()[:12], 16) % 10**10


@dataclass
class Media:
    rel: str  # المسار جوه فولدر «تصوير الفلوس» (للرسايل بس)
    path: Path
    is_video: bool
    folder: str | None  # فئة من classes.yaml، أو mixed أو coins، أو None (اختبار من غير فولدر فئة)
    test: bool
    group: int = 0  # file_group: من محتوى الملف


def scan_drive(root: Path, class_ids: list[str], cfg: OursConfig) -> tuple[list[Media], list[tuple[str, str]]]:
    """كل الصور والفيديوهات تحت root. بيرجّع (الملفات، [(مسار اتعدّى، السبب)])."""
    root = Path(root)
    if not root.is_dir():
        raise ConfigError(f"الفولدر مش موجود: {root}")
    media, skipped = [], []
    for path in sorted(p for p in root.rglob("*") if p.is_file()):
        rel = path.relative_to(root).as_posix()
        if path.name.startswith("."):
            continue
        ext = path.suffix.lower()
        if ext not in cfg.image_extensions and ext not in cfg.video_extensions:
            skipped.append((rel, "مش صورة ولا فيديو"))
            continue
        if ext in (".heic", ".heif") and not HEIC_SUPPORTED:
            skipped.append((rel, "صورة HEIC ومكتبة pillow-heif مش متسطّبة"))
            continue
        kinds = [folder_kind(part, class_ids) for part in Path(rel).parts[:-1]]
        test = TEST in kinds
        folder = next((k for k in reversed(kinds) if k not in (None, TEST)), None)
        if folder is None and not test:
            skipped.append((rel, "مش جوه فولدر فئة معروف (اسم الفولدر لازم يبدأ باسم الفئة في classes.yaml)"))
            continue
        media.append(Media(rel, path, ext in cfg.video_extensions, folder, test, file_group(path)))
    return media, skipped


# ---------- 2. تظبيط الصور والفيديو ----------


def _exif_date(img: Image.Image) -> str | None:
    """تاريخ التصوير 'YYYY:MM:DD ...' من الـ EXIF، لو موجود."""
    try:
        exif = img.getexif()
    except Exception:  # EXIF بايظ: نكمّل من غيره
        return None
    date = exif.get_ifd(0x8769).get(36867) or exif.get(306)  # DateTimeOriginal ثم DateTime
    return str(date) if date else None


def _valid(day: str) -> bool:
    try:
        datetime.strptime(day, "%Y%m%d")
        return True
    except ValueError:
        return False


def capture_date(file_name: str, inside_date: str | None, mtime: float | None) -> tuple[str | None, bool]:
    """(يوم التصوير YYYYMMDD، متأكدين؟). من جوه الملف (EXIF الصورة أو creation_time الفيديو، 'YYYY:MM:DD' أو
    'YYYY-MM-DD')، وإلا من اسم الملف (IMG20261031..، 20261031_..، WIN_20261031..): متأكدين.
    وإلا من تاريخ الملف على Drive: مش متأكدين (غالبًا يوم الرفع)، فمابيتحسبش في «يوم اختبار»."""
    if inside_date and (m := _EXIF_DATE.match(inside_date.replace("-", ":"))) and _valid("".join(m.groups())):
        return "".join(m.groups()), True
    if (m := _DATE_IN_NAME.search(file_name)) and _valid("".join(m.groups())):
        return "".join(m.groups()), True
    if mtime:
        return datetime.fromtimestamp(mtime).strftime("%Y%m%d"), False
    return None, False


def video_creation_date(path: Path) -> str | None:
    """creation_time من جوه الفيديو (ffprobe، موجود في Colab). None لو مش موجود أو ffprobe مش متسطّب."""
    import json
    import subprocess

    try:
        done = subprocess.run(["ffprobe", "-v", "quiet", "-print_format", "json", "-show_format", str(path)],
                              capture_output=True, text=True, timeout=60)
        tags = json.loads(done.stdout or "{}").get("format", {}).get("tags", {})
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None
    value = tags.get("creation_time") or tags.get("com.apple.quicktime.creationdate")
    return str(value) if value else None


def out_stem(group: int, date: str, date_sure: bool, test: bool, coins: bool, index: int) -> str:
    """index: 1 للصورة، والثانية × 10 لصورة من فيديو (عشان الاسم مايتغيرش لو إعدادات الفيديو اتغيرت)."""
    parts = [f"N{group:010d}", date]
    if not date_sure:
        parts.append(DATEGUESS_WORD)
    if test:
        parts.append(TEST_WORD)
    if coins:
        parts.append(COINS_WORD)
    parts.append(f"{index:03d}")
    return "_".join(parts)


def shrink(img: Image.Image, max_side: int) -> Image.Image:
    img = img.convert("RGB")
    if max(img.size) > max_side:
        img.thumbnail((max_side, max_side), Image.LANCZOS)
    return img


def normalize_image(path: Path, max_side: int) -> tuple[Image.Image, str | None]:
    """الصورة بالاتجاه الصح (حسب الـ EXIF) ومصغّرة، وتاريخ التصوير من الـ EXIF قبل ما يتشال."""
    with Image.open(path) as raw:
        exif_date = _exif_date(raw)
        img = shrink(ImageOps.exif_transpose(raw), max_side)
    return img, exif_date


def save_jpeg(img: Image.Image, path: Path, quality: int) -> None:
    """بيحفظ من غير EXIF خالص (من غير مكان ولا اسم موبايل ولا تاريخ)."""
    path.parent.mkdir(parents=True, exist_ok=True)
    clean = Image.new("RGB", img.size)
    clean.paste(img)
    clean.save(path, "JPEG", quality=quality)


def sharpness(gray: np.ndarray) -> float:
    """التباين بتاع الـ Laplacian: رقم صغير = صورة مهزوزة أو مش واضحة."""
    g = gray.astype(np.float32)
    lap = -4 * g[1:-1, 1:-1] + g[:-2, 1:-1] + g[2:, 1:-1] + g[1:-1, :-2] + g[1:-1, 2:]
    return float(lap.var()) if lap.size else 0.0


def _gray(rgb: np.ndarray, side: int) -> np.ndarray:
    img = Image.fromarray(rgb).convert("L")
    img.thumbnail((side, side), Image.BILINEAR)
    return np.asarray(img, dtype=np.uint8)


def select_frames(frames, min_sharpness: float, dup_distance: int, max_frames: int) -> list[tuple[float, np.ndarray]]:
    """frames: [(الثانية، صورة RGB)] بالترتيب. بيشيل المهزوز (sharpness أقل من الحد) واللي شبه الصورة اللي قبلها،
    ولو فضل أكتر من max_frames بياخد منهم على مسافات متساوية. عشان الذاكرة (فيديو طويل): لما المتشال يوصل
    2 × max_frames بنسيب واحدة وواحدة، ونكمّل ناخد واحدة كل 2 (وبعدين كل 4 ...)."""
    kept, last_hash, stride, accepted = [], None, 1, 0
    for t, rgb in frames:
        gray = _gray(rgb, 320)
        if sharpness(gray) < min_sharpness:
            continue
        h = hash_variants(np.asarray(Image.fromarray(gray).resize((THUMB, THUMB), Image.BILINEAR)))[0]
        if last_hash is not None and int(popcount(np.array([h ^ last_hash], dtype=np.uint64))[0]) <= dup_distance:
            continue
        last_hash = h
        accepted += 1
        if (accepted - 1) % stride:
            continue
        kept.append((t, rgb))
        if len(kept) >= 2 * max_frames:
            kept, stride = kept[::2], stride * 2
    if len(kept) > max_frames:
        idx = np.linspace(0, len(kept) - 1, max_frames).round().astype(int)
        kept = [kept[i] for i in sorted(set(idx.tolist()))]
    return kept


def iter_video_frames(path: Path, every_s: float, max_seconds: float | None = None):
    """(الثانية، صورة RGB) كل every_s ثانية، لحد max_seconds. OpenCV بيلف الفيديو حسب الـ metadata لوحده."""
    import cv2  # موجود في Colab؛ مش محتاجينه غير هنا

    cap = cv2.VideoCapture(str(path))
    if not cap.isOpened():
        raise ValueError("الفيديو مش بيفتح")
    try:
        fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
        step = max(1, round(fps * every_s))
        n = 0
        while True:
            if max_seconds is not None and n / fps > max_seconds:
                break
            ok = cap.grab()
            if not ok:
                break
            if n % step == 0:
                ok, bgr = cap.retrieve()
                if ok:
                    yield n / fps, cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)
            n += 1
    finally:
        cap.release()


# ---------- 3. المربعات من موديلنا ----------


@dataclass
class Detection:
    class_id: str
    conf: float
    xc: float
    yc: float
    w: float
    h: float


@dataclass
class Decision:
    status: str  # auto / review / deferred
    reason: str = ""  # سبب المراجعة (R_...)
    boxes: list[Detection] = field(default_factory=list)  # المربعات اللي بتتكتب أو بتترفع كبداية للمراجعة


def decide(folder: str | None, test: bool, detections: list[Detection], values: dict[str, int | None],
           cfg: OursConfig) -> Decision:
    """الفئة من اسم الفولدر والمربع من الموديل. values: الفئة -> القيمة (من classes.yaml)."""
    if folder in cfg.deferred:
        return Decision(DEFERRED)
    found = [d for d in detections if d.conf >= cfg.min_conf]

    def as_folder(ds):  # المربع من الموديل والفئة من الفولدر
        return [Detection(folder, d.conf, d.xc, d.yc, d.w, d.h) for d in ds]

    if folder is None:
        return Decision(REVIEW, R_NO_FOLDER_CLASS, found)
    if folder in cfg.review_always or folder == MIXED:
        return Decision(REVIEW, R_ALWAYS, found if folder == MIXED else as_folder(found))
    if test:
        return Decision(REVIEW, R_TEST, as_folder(found) if len(found) == 1 else found)
    if not found:
        return Decision(REVIEW, R_NONE)
    if len(found) > 1:
        return Decision(REVIEW, R_MANY, found)
    only = found[0]
    if only.conf < cfg.accept_conf:
        return Decision(REVIEW, R_UNSURE, as_folder(found))
    if values.get(only.class_id) != values.get(folder):
        return Decision(REVIEW, R_VALUE, as_folder(found))
    return Decision(AUTO, boxes=as_folder(found))


# ---------- 4. الكتابة ----------


def write_yolo(root: Path, stem: str, img: Image.Image, boxes: list[Detection], class_ids: list[str],
               quality: int) -> None:
    """root/images/<stem>.jpg و root/labels/<stem>.txt، وroot/data.yaml بأسامي الفئات (لو مش موجود)."""
    save_jpeg(img, root / "images" / f"{stem}.jpg", quality)
    label = root / "labels" / f"{stem}.txt"
    label.parent.mkdir(parents=True, exist_ok=True)
    lines = [f"{class_ids.index(b.class_id)} {b.xc:.6f} {b.yc:.6f} {b.w:.6f} {b.h:.6f}" for b in boxes]
    label.write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")
    names = root / "data.yaml"
    if not names.exists():
        names.write_text(yaml.safe_dump({"names": list(class_ids)}, allow_unicode=True), encoding="utf-8")


def voc_xml(file_name: str, width: int, height: int, boxes: list[Detection]) -> str:
    """ملف Pascal VOC للمربعات: Roboflow بيقراه مع الصورة، وأسامي الفئات فيه نص (مش أرقام)."""
    objects = []
    for b in boxes:
        x1, y1 = max(0, round((b.xc - b.w / 2) * width)), max(0, round((b.yc - b.h / 2) * height))
        x2, y2 = min(width, round((b.xc + b.w / 2) * width)), min(height, round((b.yc + b.h / 2) * height))
        objects.append(
            f"  <object><name>{escape(b.class_id)}</name><bndbox><xmin>{x1}</xmin><ymin>{y1}</ymin>"
            f"<xmax>{x2}</xmax><ymax>{y2}</ymax></bndbox></object>"
        )
    return (
        f"<annotation>\n  <filename>{escape(file_name)}</filename>\n"
        f"  <size><width>{width}</width><height>{height}</height><depth>3</depth></size>\n"
        + "\n".join(objects) + ("\n" if objects else "") + "</annotation>\n"
    )


def read_registry(path: Path) -> set[str]:
    """أسامي الصور اللي اترفعت على Roboflow قبل كده (عشان Run all تاني مايرفعهاش تاني)."""
    if not Path(path).is_file():
        return set()
    with open(path, encoding="utf-8", newline="") as f:
        return {row["stem"] for row in csv.DictReader(f)}


def add_to_registry(path: Path, rows: list[dict]) -> None:
    path = Path(path)
    new = not path.is_file()
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "a", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["stem", "reason", "folder"])
        if new:
            w.writeheader()
        for row in rows:
            w.writerow({k: row.get(k, "") for k in ("stem", "reason", "folder")})


def _stem_tokens(path: Path) -> list[str]:
    stem = path.stem.lower().split("_jpg.rf.")[0].split(".rf.")[0]  # اسم Roboflow: <الأصل>_jpg.rf.<hash>
    return stem.split("_")


def _label_paths(img: Path) -> list[Path]:
    """الأماكن اللي ممكن يبقى فيها ملف مربعات YOLO للصورة: .../labels/... بدل .../images/...، وجنبها."""
    out = []
    parts = list(img.parts)
    for i in range(len(parts) - 2, -1, -1):
        if parts[i].lower() == "images":
            out.append(Path(*parts[:i], "labels", *parts[i + 1 :]).with_suffix(".txt"))
            break
    out.append(img.with_suffix(".txt"))
    return out


def _images(root: Path, image_extensions: tuple[str, ...]) -> list[Path]:
    return sorted(p for p in Path(root).rglob("*") if p.is_file() and p.suffix.lower() in image_extensions)


def remove_tokens(root: Path, token: str, image_extensions: tuple[str, ...]) -> int:
    """بيشيل من داتا Roboflow المتنزّلة الصور (ومربعاتها) اللي في اسمها token (الفكة المتأجّلة). بيرجّع العدد."""
    n = 0
    for img in _images(root, image_extensions):
        if token in _stem_tokens(img):
            for label in _label_paths(img):
                label.unlink(missing_ok=True)
            img.unlink()
            n += 1
    return n


@dataclass
class ForceResult:
    changed: dict[str, int] = field(default_factory=dict)  # الفولدر -> كام مربع فئته اتغيرت
    boxes: dict[str, int] = field(default_factory=dict)  # الفولدر -> كام مربع اتراجع (اتغير أو لأ)
    many_boxes: list[str] = field(default_factory=list)  # أسامي صور فولدرات العملة اللي فيها أكتر من مربع
    null: list[str] = field(default_factory=list)  # صور من فولدر عملة من غير مربعات (Null): زي ما هي، بس غالبًا غلط

    not_ours: int = 0  # صور مش في RECORDS (اترفعت بالإيد أو اتمسحت من Drive): زي ما هي


def single_folder_of(records: list[dict], class_ids: list[str], review_always: tuple[str, ...]) -> dict[str, str]:
    """من RECORDS: اسم الصورة بحروف صغيرة -> فئة الفولدر، للصور اللي من فولدر عملة واحدة بس (مش mixed ولا
    not_egp ولا اختبار). نفس الملف في أكتر من فولدر (نفس الاسم، لأن الاسم من المحتوى) مابيدخلش: مش عارفين أنهي صح."""
    folders: dict[str, set] = {}
    for r in records:
        folders.setdefault(r["stem"].lower(), set()).add((r["folder"], r["test"]))
    out = {}
    for stem, seen in folders.items():
        if len(seen) == 1:
            ((folder, test),) = seen
            if folder in class_ids and folder not in review_always and not test:
                out[stem] = folder
    return out


def force_folder_class(root: Path, folder_of: dict[str, str], known: set[str],
                       image_extensions: tuple[str, ...]) -> ForceResult:
    """في نسخة Roboflow المتنزّلة: كل المربعات في صورة جاية من فولدر عملة واحدة بتاخد فئة الفولدر.
    folder_of: اسم صورتنا بحروف صغيرة -> فئة الفولدر، للصور اللي من فولدر عملة واحدة بس (مش mixed ولا not_egp
    ولا اختبار؛ النوت بوك بيبنيها من RECORDS). known: أسامي كل صورنا في RECORDS (بحروف صغيرة)، عشان نعدّ
    الصور اللي مش مننا. أي صورة تانية بتفضل زي ما اتراجعت.
    السبب: الـ Auto Label على Roboflow بيرسم المربع كويس بس بيخلط القيمة (ورق وبلاستيك)، والفولدر عارف القيمة.
    لو فئة الفولدر مش في أسامي data.yaml بتتزوّد في الآخر (الأرقام القديمة مابتتغيرش)."""
    root = Path(root)
    yamls = sorted(root.rglob("data.yaml"), key=lambda p: len(p.parts))
    if not yamls:
        raise ConfigError(f"{root}: مفيش data.yaml بأسامي الفئات في نسخة Roboflow")
    data = yaml.safe_load(yamls[0].read_text(encoding="utf-8")) or {}
    raw_names = data.get("names") or []
    names = [str(raw_names[k]) for k in sorted(raw_names)] if isinstance(raw_names, dict) else [str(n) for n in raw_names]
    index = {normalize_name(n): i for i, n in enumerate(names)}
    result = ForceResult()
    for img in _images(root, image_extensions):
        stem = "_".join(_stem_tokens(img))
        folder = folder_of.get(stem)
        if folder is None:
            if stem not in known:
                result.not_ours += 1
            continue
        label = next((p for p in _label_paths(img) if p.is_file()), None)
        lines = [line.split() for line in label.read_text(encoding="utf-8").splitlines() if line.strip()] if label else []
        if not lines:
            result.null.append(stem)
            continue
        key = normalize_name(folder)
        if key not in index:
            index[key] = len(names)
            names.append(folder)
        target = str(index[key])
        result.boxes[folder] = result.boxes.get(folder, 0) + len(lines)
        result.changed[folder] = result.changed.get(folder, 0) + sum(1 for t in lines if t[0] != target)
        if len(lines) > 1:
            result.many_boxes.append(stem)
        label.write_text("\n".join(" ".join([target] + t[1:]) for t in lines) + "\n", encoding="utf-8")
    # Roboflow ممكن ينزّل كذا نسخة من نفس الصورة (augmentation): الاسم مرة واحدة بس
    result.many_boxes = sorted(set(result.many_boxes))
    result.null = sorted(set(result.null))
    data["names"] = names
    data["nc"] = len(names)
    yamls[0].write_text(yaml.safe_dump(data, allow_unicode=True, sort_keys=False), encoding="utf-8")
    return result


def reviewed_stems(root: Path, image_extensions: tuple[str, ...]) -> set[str]:
    """أسامي صورنا الأصلية (n…، بحروف صغيرة) اللي في نسخة Roboflow المتنزّلة. قارنها بـ stem.lower()."""
    out = set()
    for img in Path(root).rglob("*"):
        if img.is_file() and img.suffix.lower() in image_extensions:
            out.add("_".join(_stem_tokens(img)))
    return {s for s in out if s.startswith("n")}


def test_coverage(test_counts: dict[str, int], class_ids: list[str], minimum: int,
                  skip: tuple[str, ...] = ()) -> list[str]:
    """رسالة لكل فئة صور اختبارها أقل من minimum. فاضية = الاختبار كامل."""
    out = []
    for c in class_ids:
        if c in skip:
            continue
        n = test_counts.get(c, 0)
        if n < minimum:
            out.append(f"الاختبار ناقص: {c} فيها {n} صورة اختبار من {minimum}")
    return out


def test_counts_from_manifest(path: Path) -> dict[str, int]:
    """من manifest.csv اللي prepare_data.py بيكتبه: كام صورة اختبار فيها كل فئة."""
    counts: dict[str, int] = {}
    with open(path, encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            if row.get("split") != "test" or row.get("dropped"):
                continue
            for c in {b.split(":")[0] for b in (row.get("boxes") or "").split(";") if b}:
                counts[c] = counts.get(c, 0) + 1
    return counts
