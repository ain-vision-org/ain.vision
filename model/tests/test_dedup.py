import numpy as np

from ain_data.dedup import UnionFind, hash_variants, near_duplicate_pairs, popcount

from .conftest import pattern_image


def thumb(pattern, variant="same"):
    from PIL import Image

    return np.asarray(Image.fromarray(pattern_image(pattern, variant)).resize((32, 32), Image.BILINEAR))


def test_popcount():
    x = np.array([0, 1, 3, 0xFFFFFFFFFFFFFFFF], dtype=np.uint64)
    assert popcount(x).tolist() == [0, 1, 2, 64]


def test_near_duplicates_found_and_different_images_not():
    variants = ["same", "bright", "small", "mirror", "rot90", "noise"]
    thumbs = [thumb(1, v) for v in variants] + [thumb(p) for p in range(2, 12)]
    hashes = np.array([hash_variants(t) for t in thumbs])
    pairs = set(near_duplicate_pairs(hashes, 8))
    copies = range(len(variants))
    for i in copies:  # كل نسخ الصورة 1 شبه بعض
        for j in copies:
            if i < j:
                assert (i, j) in pairs, (variants[i], variants[j])
    assert all(i in copies and j in copies for i, j in pairs)  # والصور المختلفة لأ


def test_union_find_is_transitive():
    uf = UnionFind(5)
    uf.union(0, 1)
    uf.union(3, 1)
    assert uf.groups() == [[0, 1, 3], [2], [4]]
