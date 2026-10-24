"""T10: تكرار صور الفئات القليلة في التدريب بس، عشان تاخد وزن أكبر (البلاستيك مثلًا).

فئة مربعاتها في التدريب أقل من below × الوسيط (median) بتاع الفئات اللي ليها تدريب:
بتتكرر لحد ما توصل للرقم ده تقريبًا، ومش أكتر من max_repeat مرات.
الصورة اللي فيها كذا فئة بتاخد أكبر تكرار فيهم. المراجعة والاختبار مابيتكرروش.
"""

from __future__ import annotations

import math
import statistics
from collections import Counter

from .config import DataConfig
from .convert import Item
from .split import TRAIN


def class_repeats(items: list[Item], split: dict[str, str], cfg: DataConfig) -> dict[str, int]:
    """لكل فئة ليها تدريب: هتتكرر كام مرة (1 = من غير تكرار)."""
    boxes = Counter(b.class_id for it in items if split.get(it.key) == TRAIN for b in it.boxes)
    if not boxes:
        return {}
    floor = cfg.oversample_below * statistics.median(boxes.values())
    return {c: min(cfg.oversample_max_repeat, math.ceil(floor / n)) if n < floor else 1 for c, n in boxes.items()}


def image_repeats(items: list[Item], split: dict[str, str], repeats: dict[str, int]) -> dict[str, int]:
    """لكل صورة تدريب: هتتكتب كام مرة."""
    return {
        it.key: max((repeats[c] for c in it.class_ids), default=1) for it in items if split.get(it.key) == TRAIN
    }
