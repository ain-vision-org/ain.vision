"""بصمة الصورة (dHash) وتجميع الصور الشبه بعض.

T10: كمان بصمة لكل ورقة من جوه مربعها (note_thumb)، عشان نفس الورقة متركّبة على خلفيات مختلفة تبان زي بعض.

البصمة: الصورة رمادي 9×8، وكل بِت = هل البكسل أفتح من اللي جنبه. 64 بِت.
بنعمل البصمة لـ 8 أوضاع (4 لفّات × مقلوبة ولأ) عشان نسخ Roboflow المقلوبة والمتلفّة.
صورتين شبه بعض لو الفرق بين بصمة الأولى وأي وضع من التانية <= الحد.
"""

from __future__ import annotations

import numpy as np
from PIL import Image

THUMB = 32  # مقاس الصورة المصغّرة اللي البصمة بتتعمل منها
NOTE_MIN_PIXELS = 12  # مربع أصغر من كده (في الصورة المصغّرة) مالوش بصمة: صغير أوي وبصمته مش بتفرّق
_BLOCK = 64  # عدد الصور اللي بتتقارن مرة واحدة (عشان الذاكرة)
_BIT_WEIGHTS = (1 << np.arange(64, dtype=np.uint64)).astype(np.uint64)
_POP8 = np.array([bin(i).count("1") for i in range(256)], dtype=np.uint8)


def _dhash(gray: np.ndarray) -> np.uint64:
    small = np.asarray(Image.fromarray(gray).resize((9, 8), Image.BILINEAR), dtype=np.int16)
    bits = (small[:, 1:] > small[:, :-1]).reshape(-1).astype(np.uint64)
    return np.uint64((bits * _BIT_WEIGHTS).sum(dtype=np.uint64))


def hash_variants(thumb: np.ndarray) -> np.ndarray:
    """8 بصمات (uint64): الأولى للصورة زي ما هي."""
    out = []
    for flip in (False, True):
        base = np.fliplr(thumb) if flip else thumb
        for k in range(4):
            out.append(_dhash(np.ascontiguousarray(np.rot90(base, k))))
    return np.array(out, dtype=np.uint64)


def note_thumb(gray: Image.Image, xc: float, yc: float, w: float, h: float) -> np.ndarray | None:
    """الصورة المصغّرة (THUMB×THUMB) لجوه مربع ورقة واحدة. gray: الصورة رمادي بعد اللفّ بالـ EXIF.
    None لو المربع صغير أوي."""
    width, height = gray.size
    left, top = max(0, int((xc - w / 2) * width)), max(0, int((yc - h / 2) * height))
    right, bottom = min(width, int((xc + w / 2) * width)), min(height, int((yc + h / 2) * height))
    if right - left < NOTE_MIN_PIXELS or bottom - top < NOTE_MIN_PIXELS:
        return None
    crop = gray.crop((left, top, right, bottom)).resize((THUMB, THUMB), Image.BILINEAR)
    return np.asarray(crop, dtype=np.uint8)


def popcount(x: np.ndarray) -> np.ndarray:
    if hasattr(np, "bitwise_count"):  # numpy 2
        return np.bitwise_count(x)
    return _POP8[x.view(np.uint8)].reshape(*x.shape, 8).sum(axis=-1)


def pair_distances(variants: np.ndarray, max_distance: int) -> dict[tuple[int, int], int]:
    """variants: (n, 8). كل (i, j) و i < j شبه بعض -> أقل فرق بينهم (من 64). الفرق بيتحسب في الاتجاهين
    وبناخد الأصغر، عشان النتيجة ماتعتمدش على ترتيب الصور."""
    n = len(variants)
    out: dict[tuple[int, int], int] = {}
    if n < 2:
        return out
    base = variants[:, 0]
    for start in range(0, n, _BLOCK):
        block = base[start : start + _BLOCK]
        dist = popcount(block[:, None, None] ^ variants[None, :, :]).min(axis=2)
        for bi, j in zip(*np.nonzero(dist <= max_distance)):
            i = start + int(bi)
            j = int(j)
            if i != j:
                key, d = (min(i, j), max(i, j)), int(dist[bi, j])
                out[key] = min(d, out.get(key, d))
    return out


def near_duplicate_pairs(variants: np.ndarray, max_distance: int) -> list[tuple[int, int]]:
    """variants: (n, 8). بيرجّع كل (i, j) و i < j شبه بعض."""
    return sorted(pair_distances(variants, max_distance))


class UnionFind:
    def __init__(self, n: int):
        self.parent = list(range(n))

    def find(self, x: int) -> int:
        while self.parent[x] != x:
            self.parent[x] = self.parent[self.parent[x]]
            x = self.parent[x]
        return x

    def union(self, a: int, b: int) -> None:
        ra, rb = self.find(a), self.find(b)
        if ra != rb:
            self.parent[max(ra, rb)] = min(ra, rb)

    def groups(self, members: list[int] | None = None) -> list[list[int]]:
        out: dict[int, list[int]] = {}
        for i in members if members is not None else range(len(self.parent)):
            out.setdefault(self.find(i), []).append(i)
        return sorted(out.values(), key=lambda g: g[0])
