"""قراية classes.yaml وdata_config.yaml، وتوحيد أسامي الفئات."""

from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass, field
from pathlib import Path

import yaml

MODEL_DIR = Path(__file__).resolve().parent.parent
DEFAULT_CLASSES = MODEL_DIR / "classes.yaml"
DEFAULT_CONFIG = MODEL_DIR / "data_config.yaml"

# T10: المصادر مش ثابتة. كل مصدر داتا جاهزة ليه اسم (زي roboflow أو banha) بيتكتب في النوت بوك،
# وأي مصدر غير ours داتا جاهزة: تدريب ومراجعة بس، عمرها ما تروح الاختبار.
OURS = "ours"
SIDES = ("front", "back", "unknown")
_SOURCE_NAME = re.compile(r"^[a-z][a-z0-9_]*$")


def check_source_name(name: str) -> str:
    """اسم المصدر: حروف إنجليزي صغيرة وأرقام و_ بس، وبيبدأ بحرف."""
    if not _SOURCE_NAME.match(name):
        raise ConfigError(f"اسم المصدر '{name}' لازم حروف إنجليزي صغيرة وأرقام و_ بس، ويبدأ بحرف")
    return name

_ARABIC_DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹", "01234567890123456789")
_SEPARATORS = re.compile(r"[\s_\-]+")


class ConfigError(Exception):
    pass


def normalize_name(name: str) -> str:
    """'10_Front' و' 10 front ' و'١٠-front' كلهم بيبقوا '10 front'."""
    text = unicodedata.normalize("NFKC", str(name)).translate(_ARABIC_DIGITS).lower()
    return _SEPARATORS.sub(" ", text).strip()


@dataclass(frozen=True)
class ClassInfo:
    id: str
    ar: str
    value: int | None
    material: str


@dataclass(frozen=True)
class Mapping:
    """الاسم الأصلي اتربط بإيه. class_id = None يعني متشال (ignore)."""

    class_id: str | None
    side: str
    confirmed: bool
    note: str = ""

    @property
    def ignored(self) -> bool:
        return self.class_id is None


@dataclass
class ClassTable:
    classes: list[ClassInfo]
    _global: dict[str, Mapping] = field(default_factory=dict)
    _by_source: dict[tuple[str, str], Mapping] = field(default_factory=dict)

    @property
    def ids(self) -> list[str]:
        return [c.id for c in self.classes]

    def info(self, class_id: str) -> ClassInfo:
        return next(c for c in self.classes if c.id == class_id)

    def resolve(self, source: str, raw_name: str) -> Mapping | None:
        """None يعني الاسم مش في الجدول خالص."""
        key = normalize_name(raw_name)
        return self._by_source.get((source, key)) or self._global.get(key)

    def all_mappings(self) -> list[Mapping]:
        return list(self._global.values()) + list(self._by_source.values())


def _require(entry: dict, key: str, where: str):
    if key not in entry:
        raise ConfigError(f"{where}: ناقص '{key}'")
    return entry[key]


def load_classes(path: Path = DEFAULT_CLASSES) -> ClassTable:
    data = yaml.safe_load(Path(path).read_text(encoding="utf-8")) or {}
    classes = []
    for n, entry in enumerate(data.get("classes") or [], 1):
        where = f"{path}: الفئة رقم {n}"
        classes.append(
            ClassInfo(
                id=str(_require(entry, "id", where)),
                ar=str(_require(entry, "ar", where)),
                value=entry.get("value"),
                material=str(_require(entry, "material", where)),
            )
        )
    if not classes:
        raise ConfigError(f"{path}: مفيش فئات")
    ids = [c.id for c in classes]
    if len(set(ids)) != len(ids):
        raise ConfigError(f"{path}: فيه فئة متكررة")

    table = ClassTable(classes=classes)

    def add(entry: dict, where: str, class_id: str | None, side: str) -> None:
        name = normalize_name(_require(entry, "name", where))
        confirmed = _require(entry, "confirmed", where)
        if not isinstance(confirmed, bool):
            raise ConfigError(f"{where}: confirmed لازم true أو false")
        source = entry.get("source")
        if source is not None and not _SOURCE_NAME.match(str(source)):
            raise ConfigError(f"{where}: اسم مصدر غلط '{source}'")
        mapping = Mapping(class_id, side, confirmed, str(entry.get("note") or ""))
        target, key = (table._global, name) if source is None else (table._by_source, (source, name))
        if key in target:
            raise ConfigError(f"{where}: الاسم '{name}' متكرر")
        target[key] = mapping

    for n, entry in enumerate(data.get("aliases") or [], 1):
        where = f"{path}: الاسم رقم {n} في aliases"
        class_id = str(_require(entry, "class", where))
        if class_id not in ids:
            raise ConfigError(f"{where}: الفئة '{class_id}' مش في classes")
        side = entry.get("side", "unknown")
        if side not in SIDES:
            raise ConfigError(f"{where}: side لازم front أو back أو unknown")
        add(entry, where, class_id, side)
    for n, entry in enumerate(data.get("ignore") or [], 1):
        add(entry, f"{path}: الاسم رقم {n} في ignore", None, "unknown")
    return table


@dataclass(frozen=True)
class DataConfig:
    seed: int
    ours_test_fraction: float
    val_fraction: float
    hash_max_distance: int
    note_hash_max_distance: int
    warn_group_fraction: float
    warn_group_min_images: int
    min_box_size: float
    target_train_boxes: int
    target_test_boxes: int
    oversample_below: float
    oversample_max_repeat: int
    image_extensions: tuple[str, ...]
    # الكلمة -> (نوع الظرف، المعنى بالعربي)
    condition_words: dict[str, tuple[str, str]]
    # نوع الظرف -> الاسم بالعربي
    condition_kinds: dict[str, str]
    # T10b: الاختبار من صور فولدر الاختبار بس (الكلمة test في اسم الصورة)، مش اختيار عشوائي
    test_from_folder: bool = False
    # T10b: جدول تجربة حدود الشبه في التقرير (فاضي = مفيش جدول)
    sweep_image: tuple[int, ...] = ()
    sweep_note: tuple[int, ...] = ()
    target_val_boxes: int = 0


def load_config(path: Path = DEFAULT_CONFIG) -> DataConfig:
    data = yaml.safe_load(Path(path).read_text(encoding="utf-8")) or {}
    words: dict[str, tuple[str, str]] = {}
    kinds: dict[str, str] = {}
    for kind, spec in (data.get("conditions") or {}).items():
        kinds[kind] = spec["ar"]
        for word, ar in spec["values"].items():
            word = str(word).lower()
            if word in words:
                raise ConfigError(f"{path}: كلمة الظرف '{word}' متكررة")
            words[word] = (kind, ar)
    kinds["phone"] = "الموبايل"
    try:
        cfg = DataConfig(
            seed=int(data["seed"]),
            ours_test_fraction=float(data["split"]["ours_test_fraction"]),
            val_fraction=float(data["split"]["val_fraction"]),
            hash_max_distance=int(data["dedup"]["hash_max_distance"]),
            note_hash_max_distance=int(data["dedup"]["note_hash_max_distance"]),
            warn_group_fraction=float(data["dedup"]["warn_group_fraction"]),
            warn_group_min_images=int(data["dedup"]["warn_group_min_images"]),
            min_box_size=float(data["boxes"]["min_size"]),
            target_train_boxes=int(data["targets"]["train_boxes"]),
            target_test_boxes=int(data["targets"]["test_boxes"]),
            oversample_below=float(data["oversample"]["below"]),
            oversample_max_repeat=int(data["oversample"]["max_repeat"]),
            image_extensions=tuple(e.lower() for e in data["image_extensions"]),
            condition_words=words,
            condition_kinds=kinds,
            test_from_folder=bool(data["split"].get("test_from_folder", False)),
            sweep_image=tuple(int(x) for x in data["dedup"].get("sweep_image") or ()),
            sweep_note=tuple(int(x) for x in data["dedup"].get("sweep_note") or ()),
            target_val_boxes=int(data["targets"].get("val_boxes", 0)),
        )
    except (KeyError, TypeError) as exc:
        raise ConfigError(f"{path}: إعداد ناقص {exc}") from exc
    for name in ("ours_test_fraction", "val_fraction"):
        if not 0 <= getattr(cfg, name) < 1:
            raise ConfigError(f"{path}: {name} لازم بين 0 و1")
    return cfg
