"""T10: صور الفئات القليلة بتتكرر في التدريب بس."""

from __future__ import annotations

from dataclasses import replace

import numpy as np

from ain_data.balance import class_repeats, image_repeats
from ain_data.config import load_config
from ain_data.convert import Box, Item

CFG = replace(load_config(), oversample_below=0.5, oversample_max_repeat=4)


def item(key, *classes):
    boxes = [Box(c, "unknown", 0.5, 0.5, 0.2, 0.2) for c in classes]
    return Item(key=key, source="roboflow", root_label="r", path=None, rel=key, boxes=boxes, thumb=np.zeros((32, 32)))


def test_rare_class_repeats_until_half_the_median_and_not_more_than_max():
    items = [item(f"p{i}", "paper") for i in range(100)] + [item(f"q{i}", "paper2") for i in range(100)]
    items += [item(f"m{i}", "polymer") for i in range(20)] + [item("t", "tiny")]
    split = {it.key: "train" for it in items}
    repeats = class_repeats(items, split, CFG)
    # الوسيط = 60 (بين 20 و100)، والنص = 30: البلاستيك 20 -> مرتين، والصغيرة 1 -> 4 بس (الحد)
    assert repeats == {"paper": 1, "paper2": 1, "polymer": 2, "tiny": 4}


def test_only_train_counts_and_repeats_and_image_takes_the_biggest():
    items = [item(f"p{i}", "paper") for i in range(10)] + [item("mixed", "paper", "polymer"), item("val", "polymer")]
    split = {it.key: "train" for it in items}
    split["val"] = "val"
    repeats = class_repeats(items, split, CFG)
    assert repeats == {"paper": 1, "polymer": 3}  # الوسيط 6، والنص 3، والبلاستيك ليه 1 بس في التدريب
    per_image = image_repeats(items, split, repeats)
    assert per_image["mixed"] == 3 and per_image["p0"] == 1 and "val" not in per_image


def test_no_training_images_means_no_repeats():
    assert class_repeats([item("a", "x")], {"a": "val"}, CFG) == {}
