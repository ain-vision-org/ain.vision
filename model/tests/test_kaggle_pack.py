"""T10c: الداتا على Kaggle كام جزء كبير (ain_data/kaggle_pack.py)، مش آلاف الملفات."""

from __future__ import annotations

import json
import zipfile

import pytest

from ain_data import kaggle_pack as kp


def make_data(root, n=5, size=100):
    for i in range(n):
        for d, ext in (("images", "jpg"), ("labels", "txt")):
            (root / d / "train").mkdir(parents=True, exist_ok=True)
            (root / d / "train" / f"{i}.{ext}").write_bytes(b"x" * size)
    (root / "data.yaml").write_text("names: [a]\n")
    (root / "manifest.csv").write_text("split,file\n")
    (root / "sources.md").write_text("s")
    return root


def test_pack_makes_few_bin_parts_and_small_files_only(tmp_path):
    data = make_data(tmp_path / "data")
    out = tmp_path / "up"
    info = kp.pack_for_kaggle(data, out, max_bytes=450)
    names = sorted(p.name for p in out.iterdir())
    assert all(p.is_file() for p in out.iterdir())  # مفيش فولدرات: Kaggle مايفكّش حاجة
    assert not any(n.endswith(".zip") for n in names)  # .bin مش .zip عشان Kaggle مايفكّهوش
    assert {"data.yaml", "manifest.csv", "sources.md", "shards.json"} <= set(names)
    assert info["files"] == 10 and sum(s["files"] for s in info["shards"]) == 10
    assert len(info["shards"]) == 3  # 450 بايت لكل جزء تقريبًا = 4 ملفات (100 بايت) في الجزء
    assert json.loads((out / "shards.json").read_text()) == info
    for s in info["shards"]:
        assert (out / s["name"]).stat().st_size == s["bytes"]
        with zipfile.ZipFile(out / s["name"]) as z:
            assert all(i.compress_type == zipfile.ZIP_STORED for i in z.infolist())  # الصور مضغوطة أصلًا


def test_pack_then_unpack_gives_the_same_files(tmp_path):
    data = make_data(tmp_path / "data")
    out = tmp_path / "up"
    info = kp.pack_for_kaggle(data, out, max_bytes=300)
    dest = tmp_path / "dest"
    for s in info["shards"]:
        assert kp.unpack_shard(out / s["name"], s, dest) == s["files"]
        assert not (out / s["name"]).exists()  # الجزء بيتمسح بعد ما يتفك
    assert sorted(p.relative_to(dest).as_posix() for p in dest.rglob("*") if p.is_file()) == sorted(
        p.relative_to(data).as_posix() for d in ("images", "labels") for p in (data / d).rglob("*") if p.is_file())


def test_unpack_checks_size_count_and_paths(tmp_path):
    data = make_data(tmp_path / "data", n=2)
    out = tmp_path / "up"
    info = kp.pack_for_kaggle(data, out)
    (shard_entry,) = info["shards"]
    with pytest.raises(ValueError, match="الحجم"):
        kp.unpack_shard(out / shard_entry["name"], {**shard_entry, "bytes": 1}, tmp_path / "d")
    with pytest.raises(ValueError, match="ملف مش"):
        kp.unpack_shard(out / shard_entry["name"], {**shard_entry, "files": 99}, tmp_path / "d")
    evil = tmp_path / "evil.bin"
    with zipfile.ZipFile(evil, "w") as z:
        z.writestr("../outside.txt", "x")
    with pytest.raises(ValueError, match="مسار غريب"):
        kp.unpack_shard(evil, {"name": "evil.bin", "files": 1, "bytes": evil.stat().st_size}, tmp_path / "d")
    assert not (tmp_path / "outside.txt").exists()


def test_pack_needs_images_and_the_required_small_files(tmp_path):
    (tmp_path / "empty").mkdir()
    with pytest.raises(ValueError, match="مفيش صور"):
        kp.pack_for_kaggle(tmp_path / "empty", tmp_path / "up")
    data = make_data(tmp_path / "data", n=1)
    (data / "manifest.csv").unlink()
    with pytest.raises(ValueError, match="manifest.csv"):
        kp.pack_for_kaggle(data, tmp_path / "up2")


def test_missing_on_kaggle_finds_parts_kaggle_unpacked():
    info = {"shards": [{"name": "ain-data-000.bin"}, {"name": "ain-data-001.bin"}]}
    listing = "name  size  creationDate\nain-data-000.bin  500MB\nain-data-001.bin  400MB\nshards.json 1KB\ndata.yaml 1KB\nmanifest.csv 2MB\n"
    assert kp.missing_on_kaggle(listing, info) == []
    unpacked = "name size\nimages/train/a.jpg 1KB\nshards.json 1KB\ndata.yaml 1KB\nmanifest.csv 2MB\n"
    assert kp.missing_on_kaggle(unpacked, info) == ["ain-data-000.bin", "ain-data-001.bin"]
