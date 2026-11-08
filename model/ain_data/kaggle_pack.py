"""T10c: الداتا على Kaggle كام ملف كبير بدل آلاف الصور.

اللي حصل: prepare_colab.ipynb رفع الداتا بـ --dir-mode zip، وKaggle فكّ الـ zip وخزّنها 32.3 ألف ملف لوحده.
وتنزيل الداتا كلها (اللي Kaggle بيجمّعها في zip واحد) رجّع 404، بالـ CLI وبـ kagglehub، برقم النسخة ومن غيره.
اللي اشتغل: تنزيل ملف واحد بالاسم (`kaggle datasets download X -f data.yaml`).

فالحل:
- prepare_colab بيحط الصور والمربعات في «أجزاء» (shards): zip من غير ضغط (الصور jpg مضغوطة أصلًا)، كل جزء لحد
  max_bytes تقريبًا، وامتداده .bin مش .zip عشان Kaggle مايفكّوش تاني. والملفات الصغيرة (data.yaml، manifest.csv،
  التقارير) بتترفع زي ما هي، ومعاهم shards.json: أسامي الأجزاء وحجم كل واحد وعدد ملفاته.
- train_colab بينزّل الملفات الصغيرة وshards.json بـ -f، وبعدين كل جزء بـ -f، ويتأكد من حجمه، ويفكّه.
"""

from __future__ import annotations

import json
import zipfile
from pathlib import Path

SHARDS_FILE = "shards.json"
SHARD_PREFIX = "ain-data-"
SHARD_SUFFIX = ".bin"  # zip جواه، بس Kaggle مابيعرفوش فمابيفكّوش
PACKED_DIRS = ("images", "labels")  # الفولدرات اللي بتدخل الأجزاء
SMALL_FILES = ("data.yaml", "manifest.csv", "report.md", "sources.md", "ours_summary.md")
REQUIRED_SMALL = ("data.yaml", "manifest.csv")


def pack_for_kaggle(data_dir: Path, out_dir: Path, max_bytes: int = 500 * 1024 * 1024) -> dict:
    """data_dir (من prepare_data.py) -> out_dir: أجزاء .bin + الملفات الصغيرة + shards.json. مفيش فولدرات جوه out_dir
    (عشان مايبقاش فيه حاجة يفكّها Kaggle). بيرجّع محتوى shards.json."""
    data_dir, out_dir = Path(data_dir), Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    files = sorted(p for d in PACKED_DIRS if (data_dir / d).is_dir() for p in (data_dir / d).rglob("*") if p.is_file())
    if not files:
        raise ValueError(f"{data_dir}: مفيش صور ولا مربعات (images/ و labels/) أحطها في الأجزاء")
    shards, current, size, n = [], None, 0, 0

    def close():
        if current is not None:
            current.close()
            path = out_dir / shards[-1]["name"]
            shards[-1]["bytes"] = path.stat().st_size

    for f in files:
        f_size = f.stat().st_size
        if current is None or (size > 0 and size + f_size > max_bytes):
            close()
            name = f"{SHARD_PREFIX}{len(shards):03d}{SHARD_SUFFIX}"
            shards.append({"name": name, "files": 0, "bytes": 0})
            current = zipfile.ZipFile(out_dir / name, "w", compression=zipfile.ZIP_STORED)
            size = 0
        current.write(f, f.relative_to(data_dir).as_posix())
        shards[-1]["files"] += 1
        size += f_size
        n += 1
    close()
    for name in SMALL_FILES:
        if (data_dir / name).is_file():
            (out_dir / name).write_bytes((data_dir / name).read_bytes())
    missing = [n_ for n_ in REQUIRED_SMALL if not (out_dir / n_).is_file()]
    if missing:
        raise ValueError(f"{data_dir}: ناقص {', '.join(missing)}")
    info = {"version": 1, "files": n, "shards": shards}
    (out_dir / SHARDS_FILE).write_text(json.dumps(info, indent=1), encoding="utf-8")
    return info


def read_shards(path: Path) -> dict:
    info = json.loads(Path(path).read_text(encoding="utf-8"))
    if not info.get("shards"):
        raise ValueError(f"{path}: مفيش أجزاء")
    return info


def unpack_shard(shard: Path, entry: dict, data_dir: Path) -> int:
    """بيتأكد إن حجم الجزء وعدد ملفاته زي shards.json، ويفكّه في data_dir، ويمسحه. بيرجّع عدد الملفات."""
    shard, data_dir = Path(shard), Path(data_dir)
    if shard.stat().st_size != entry["bytes"]:
        raise ValueError(f"{shard.name}: الحجم {shard.stat().st_size} مش {entry['bytes']} (التنزيل ناقص؟)")
    with zipfile.ZipFile(shard) as z:
        names = z.namelist()
        if len(names) != entry["files"]:
            raise ValueError(f"{shard.name}: فيه {len(names)} ملف مش {entry['files']}")
        for name in names:  # مفيش مسار يطلع برّه data_dir
            if name.startswith("/") or ".." in Path(name).parts:
                raise ValueError(f"{shard.name}: مسار غريب {name}")
        z.extractall(data_dir)
    shard.unlink()
    return len(names)


def missing_on_kaggle(listing: str, info: dict) -> list[str]:
    """الملفات اللي المفروض تبقى على Kaggle (الأجزاء وshards.json والصغيرة المطلوبة) ومش في ناتج
    `kaggle datasets files`. لو الأجزاء ناقصة يبقى Kaggle فكّها (زي ما عمل في images.zip)."""
    wanted = [s["name"] for s in info["shards"]] + [SHARDS_FILE, *REQUIRED_SMALL]
    return [name for name in wanted if name not in (listing or "")]
