"""T10: نفس الورقة متركّبة على خلفيات مختلفة لازم تروح قسم واحد (البصمة من جوه مربع الورقة)."""

from __future__ import annotations

import numpy as np
from PIL import Image

from dataclasses import replace

from ain_data.config import load_classes, load_config
from ain_data.convert import scan_source, to_items
from ain_data.dedup import hash_variants, near_duplicate_pairs, note_thumb
from ain_data.split import make_split, verify_split

from .conftest import FIXTURE_CLASSES

# الاختبارات القديمة (T05/T10a) على الاختيار العشوائي للاختبار؛ وضع فولدر الاختبار (T10b) ليه اختبارات لوحده
CFG = replace(load_config(), test_from_folder=False)
SIZE = 160


def texture(seed: int, shape: tuple[int, int], cells: int = 8) -> np.ndarray:
    small = np.random.default_rng(seed).integers(0, 256, (cells, cells), dtype=np.uint8)
    return np.asarray(Image.fromarray(small).resize(shape[::-1], Image.BICUBIC), dtype=np.uint8)


def pasted(note: int, background: int, x: int, y: int) -> tuple[Image.Image, tuple]:
    """ورقة (note) متركّبة على خلفية (background) عند (x, y). بيرجّع الصورة ومربع YOLO."""
    img = texture(1000 + background, (SIZE, SIZE)).copy()
    h, w = 50, 90
    img[y : y + h, x : x + w] = texture(note, (h, w))
    box = ((x + w / 2) / SIZE, (y + h / 2) / SIZE, w / SIZE, h / SIZE)
    return Image.fromarray(img).convert("RGB"), box


def write_source(root, photos):
    """photos: [(اسم الصورة، رقم الورقة، رقم الخلفية، x، y)] -> فولدر بشكل تصدير YOLO."""
    (root / "images").mkdir(parents=True)
    (root / "labels").mkdir()
    (root / "data.yaml").write_text("names: ['20', '50']\n", encoding="utf-8")
    for name, note, background, x, y in photos:
        img, (xc, yc, w, h) = pasted(note, background, x, y)
        img.save(root / "images" / f"{name}.jpg", quality=95)
        (root / "labels" / f"{name}.txt").write_text(f"{note % 2} {xc} {yc} {w} {h}\n", encoding="utf-8")


def test_note_hash_matches_same_note_on_other_background_only():
    a1, box1 = pasted(1, 1, 10, 20)
    a2, box2 = pasted(1, 2, 60, 90)
    b, box3 = pasted(2, 1, 10, 20)
    whole = np.array([hash_variants(np.asarray(i.convert("L").resize((32, 32)))) for i in (a1, a2)])
    assert near_duplicate_pairs(whole, CFG.hash_max_distance) == []  # الصورة كلها مختلفة
    notes = np.array([hash_variants(note_thumb(i.convert("L"), *box)) for i, box in ((a1, box1), (a2, box2), (b, box3))])
    assert near_duplicate_pairs(notes, CFG.note_hash_max_distance) == [(0, 1)]  # الورقة نفسها شبه بعض بس


def test_note_hash_skips_tiny_boxes():
    img, _ = pasted(1, 1, 10, 20)
    assert note_thumb(img.convert("L"), 0.5, 0.5, 0.02, 0.02) is None


def test_same_note_on_different_backgrounds_goes_to_one_split(tmp_path):
    photos = [(f"note1_bg{bg}", 1, bg, 5 + 12 * bg, 10 + 9 * bg) for bg in range(1, 5)]
    photos += [(f"note2_bg{bg}", 2, bg, 60 - 8 * bg, 100 - 10 * bg) for bg in range(1, 5)]
    photos += [(f"other{n}", 10 + n, 20 + n, 30, 40) for n in range(12)]
    write_source(tmp_path / "egy", photos)
    raws, problems = scan_source("egycurrency", tmp_path / "egy", "egycurrency", CFG)
    assert problems == []
    table = load_classes(FIXTURE_CLASSES)
    items = sorted(to_items(raws, table, CFG)[0], key=lambda it: it.key)
    result = make_split(items, CFG)
    assert verify_split(items, result) == []
    assert result.note_pairs >= 6  # الأزواج دي اتمسكت بالورقة بس، مش بالصورة كلها
    for note in ("note1_", "note2_"):
        keys = [it.key for it in items if note in it.key]
        assert len({result.split[k] for k in keys}) == 1, note
        assert len({result.group[k] for k in keys}) == 1, note
    assert {"train", "val"} <= set(result.split.values())  # والباقي اتقسم عادي
