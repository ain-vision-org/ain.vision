"""الداتا الوهمية: ملفات المربعات في fixtures/sources/، والصور بتتولّد هنا في فولدر مؤقت (مفيش صور على git)."""

from __future__ import annotations

import shutil
from pathlib import Path

import numpy as np
import pytest
import yaml
from PIL import Image

FIXTURES = Path(__file__).parent / "fixtures"
SOURCES = FIXTURES / "sources"
FIXTURE_CLASSES = FIXTURES / "classes.yaml"
SIZE = 64


def pattern_image(pattern: int, variant: str = "same") -> np.ndarray:
    """صورة رمادي ناعمة عشوائية ثابتة لكل pattern، وvariant بيعمل نسخة شبهها."""
    rng = np.random.default_rng(pattern)
    small = Image.fromarray(rng.integers(0, 256, (6, 6), dtype=np.uint8))
    img = np.asarray(small.resize((SIZE, SIZE), Image.BICUBIC), dtype=np.int16)
    if variant == "bright":
        img = img + 25
    elif variant == "mirror":
        img = img[:, ::-1]
    elif variant == "rot90":
        img = np.rot90(img)
    elif variant == "noise":
        img = img + np.random.default_rng(pattern + 1000).normal(0, 3, img.shape)
    elif variant == "small":
        small_img = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).resize((48, 48), Image.BILINEAR)
        return np.asarray(small_img)
    elif variant != "same":
        raise ValueError(variant)
    return np.clip(img, 0, 255).astype(np.uint8)


def write_image(path: Path, pattern: int, variant: str = "same") -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(pattern_image(pattern, variant)).convert("RGB").save(path, quality=95)


@pytest.fixture
def sources(tmp_path) -> Path:
    """نسخة من fixtures/sources/ ومعاها الصور."""
    root = tmp_path / "sources"
    shutil.copytree(SOURCES, root)
    spec = yaml.safe_load((SOURCES / "images.yaml").read_text(encoding="utf-8"))
    for entry in spec:
        write_image(root / entry["path"], entry["pattern"], entry["variant"])
    return root
