import pytest

from ain_data.config import ConfigError, load_classes, load_config
from ain_data.convert import (
    BAD_IMAGE, BAD_LABEL, BOX_CLIPPED, BOX_DROPPED, EXIF_ROTATED, EXIF_UNSURE, IGNORED_IMAGE, NO_LABEL,
    OURS_NAME, OURS_WORD,
    name_inventory, origin_stem, parse_ours_name, scan_source, to_items,
)

from PIL import Image

from .conftest import FIXTURE_CLASSES, pattern_image, write_image

CFG = load_config()


def scan(sources, name):
    return scan_source(name, sources / name, name, CFG)


def test_origin_stem():
    assert origin_stem("IMG_001_jpg.rf.4f3a2b") == "img_001"
    assert origin_stem("photo_PNG.rf.ABC123") == "photo"
    assert origin_stem("IMG_001") is None


def test_parse_ours_name():
    note, date, conditions, unknown, test, guessed = parse_ours_name("N012_20261101_day_folded_hand_ph-samsung_01", CFG)
    assert test is False and guessed is False
    assert parse_ours_name("N0000000012_20261101_test_003", CFG)[4:] == (True, False)  # T10b: فولدر الاختبار
    assert parse_ours_name("N0000000012_20261101_dateguess_0015", CFG)[3:] == ([], False, True)  # T10b: تاريخ مش مضمون
    assert (note, date) == ("12", "20261101")
    assert set(conditions) == {("light", "day"), ("state", "folded"), ("hold", "hand"), ("phone", "samsung")}
    assert unknown == []
    assert parse_ours_name("n3_20261101_sunny", CFG)[3] == ["sunny"]
    assert parse_ours_name("IMG_9999", CFG) is None
    assert parse_ours_name("N1_20261340_day", CFG) is None  # تاريخ غلط


def test_voc_kaggle(sources):
    raws, problems = scan(sources, "kaggle")
    by_rel = {r.rel: r for r in raws}
    assert set(by_rel) == {f"k0{i}.jpg" for i in (1, 2, 3, 4, 5, 6, 8, 9)}
    k01 = by_rel["k01.jpg"].boxes[0]
    assert k01.name == "50"
    assert (k01.xc, k01.yc, k01.w, k01.h) == pytest.approx((0.5, 0.5, 0.75, 0.5))
    assert [(p.kind, p.path) for p in problems] == [(NO_LABEL, "kaggle/k07.jpg")]


def test_yolo_roboflow_reads_all_splits_and_polygons(sources):
    raws, problems = scan(sources, "roboflow")
    assert problems == []
    rels = {r.rel for r in raws}
    assert "test/images/IMG_001_jpg.rf.a3.jpg" in rels  # الـ test بتاعهم بيتقرا كمان
    poly = next(r for r in raws if "IMG_011" in r.rel).boxes[0]
    assert poly.name == "200 front"
    assert (poly.xc, poly.yc, poly.w, poly.h) == pytest.approx((0.4, 0.45, 0.4, 0.5))
    empty = next(r for r in raws if "IMG_012" in r.rel)
    assert empty.boxes == []


def test_yolo_and_voc_give_same_boxes(tmp_path):
    write_image(tmp_path / "voc" / "a.jpg", 1)
    (tmp_path / "voc" / "a.xml").write_text(
        "<annotation><object><name>50</name><bndbox><xmin>16</xmin><ymin>8</ymin>"
        "<xmax>48</xmax><ymax>40</ymax></bndbox></object></annotation>"
    )
    write_image(tmp_path / "yolo" / "images" / "a.jpg", 1)
    (tmp_path / "yolo" / "labels").mkdir()
    (tmp_path / "yolo" / "labels" / "a.txt").write_text("0 0.5 0.375 0.5 0.5\n")
    (tmp_path / "yolo" / "classes.txt").write_text("50\n")
    voc = scan_source("kaggle", tmp_path / "voc", "kaggle", CFG)[0][0].boxes[0]
    yolo = scan_source("kaggle", tmp_path / "yolo", "kaggle", CFG)[0][0].boxes[0]
    assert (voc.name, voc.xc, voc.yc, voc.w, voc.h) == pytest.approx((yolo.name, yolo.xc, yolo.yc, yolo.w, yolo.h))


def test_bad_files(tmp_path):
    root = tmp_path / "r"
    (root / "labels").mkdir(parents=True)
    (root / "images").mkdir()
    (root / "data.yaml").write_text("names: ['50']\n")
    (root / "images" / "broken.jpg").write_bytes(b"not an image")
    (root / "labels" / "broken.txt").write_text("0 0.5 0.5 0.1 0.1\n")
    write_image(root / "images" / "bad_index.jpg", 1)
    (root / "labels" / "bad_index.txt").write_text("7 0.5 0.5 0.1 0.1\n")
    write_image(root / "images" / "bad_line.jpg", 2)
    (root / "labels" / "bad_line.txt").write_text("0 0.5 0.5\n")
    raws, problems = scan_source("roboflow", root, "roboflow", CFG)
    assert raws == []
    assert sorted((p.kind, p.path) for p in problems) == [
        (BAD_IMAGE, "roboflow/images/broken.jpg"),
        (BAD_LABEL, "roboflow/images/bad_index.jpg"),
        (BAD_LABEL, "roboflow/images/bad_line.jpg"),
    ]


def test_yolo_without_names_file_stops(tmp_path):
    write_image(tmp_path / "images" / "a.jpg", 1)
    (tmp_path / "labels").mkdir()
    (tmp_path / "labels" / "a.txt").write_text("0 0.5 0.5 0.1 0.1\n")
    with pytest.raises(ConfigError, match="data.yaml"):
        scan_source("roboflow", tmp_path, "roboflow", CFG)


def test_missing_folder_stops(tmp_path):
    with pytest.raises(ConfigError, match="مش موجود"):
        scan_source("kaggle", tmp_path / "nope", "kaggle", CFG)


def test_to_items_maps_clips_and_drops(sources):
    table = load_classes(FIXTURE_CLASSES)
    raws = scan(sources, "kaggle")[0] + scan(sources, "ours")[0]
    items, problems = to_items(raws, table, CFG)
    kinds = {(p.kind, p.path) for p in problems}
    assert (IGNORED_IMAGE, "kaggle/k06.jpg") in kinds
    assert (BOX_CLIPPED, "kaggle/k05.jpg") in kinds
    assert (BOX_DROPPED, "kaggle/k05.jpg") in kinds
    assert (OURS_NAME, "ours/train/images/IMG_9999.jpg") in kinds
    assert (OURS_WORD, "ours/train/images/N007_20261115_day_written_wood_sunny_01.jpg") in kinds
    by_key = {it.key: it for it in items}
    assert "kaggle/k06.jpg" not in by_key
    k05 = by_key["kaggle/k05.jpg"]
    assert [b.class_id for b in k05.boxes] == ["egp100_paper"]  # المربع الصغير اتشال
    b = k05.boxes[0]
    assert b.xc - b.w / 2 == pytest.approx(0.0) and b.xc + b.w / 2 == pytest.approx(40 / 64)
    ours = by_key["ours/train/images/N009_20261120_day_hand_01_jpg.rf.zz9.jpg"]
    assert (ours.note_id, ours.date, ours.origin) == ("9", "20261120", "ours:n009_20261120_day_hand_01")
    assert ours.boxes[0].class_id == "egp20_polymer" and ours.boxes[0].side == "back"


def test_inventory_marks_unknown_and_unconfirmed(sources, unconfirmed_classes):
    raws = scan(sources, "roboflow")[0]
    rows = name_inventory(raws, load_classes(unconfirmed_classes))
    by_name = {r["name"]: r for r in rows}
    assert by_name["10 front"]["count"] == 3
    assert by_name["10 front"]["mapping"].class_id == "egp10_paper"
    assert not by_name["10 front"]["mapping"].confirmed
    rows = name_inventory(scan(sources, "ours")[0], load_classes(unconfirmed_classes))
    assert {r["name"] for r in rows if r["mapping"] is None} == {"10 polymer front", "20 polymer back"}


VOC_BOX = "<object><name>50</name><bndbox><xmin>8</xmin><ymin>4</ymin><xmax>24</xmax><ymax>12</ymax></bndbox></object>"


def test_voc_same_names_in_train_and_test_folders(tmp_path):
    """train/images/1.jpg + train/annotations/1.xml، ونفس الأسامي في test/."""
    for split, pattern in (("train", 1), ("test", 2)):
        write_image(tmp_path / split / "images" / "1.jpg", pattern)
        (tmp_path / split / "annotations").mkdir()
        (tmp_path / split / "annotations" / "1.xml").write_text(f"<annotation>{VOC_BOX}</annotation>")
    raws, problems = scan_source("kaggle", tmp_path, "kaggle", CFG)
    assert problems == [] and len(raws) == 2
    # تعادل حقيقي (ملفين XML بنفس البعد): مانخمّنش
    write_image(tmp_path / "x" / "2.jpg", 3)
    for d in ("a", "b"):
        (tmp_path / d).mkdir()
        (tmp_path / d / "2.xml").write_text(f"<annotation>{VOC_BOX}</annotation>")
    raws, problems = scan_source("kaggle", tmp_path, "kaggle", CFG)
    assert [(p.kind, p.path) for p in problems] == [(NO_LABEL, "kaggle/x/2.jpg")]


def save_rotated(path, size=(64, 32)):
    """صورة خام 64×32 وEXIF بيقول تتلف 90 (يعني ultralytics بيشوفها 32×64)."""
    path.parent.mkdir(parents=True, exist_ok=True)
    img = Image.fromarray(pattern_image(1)).resize(size).convert("RGB")
    exif = Image.Exif()
    exif[0x0112] = 6
    img.save(path, exif=exif)


def test_exif_rotated_voc(tmp_path):
    save_rotated(tmp_path / "ok" / "a.jpg")  # الـ XML على الصورة الملفوفة (32×64)
    (tmp_path / "ok" / "a.xml").write_text(
        f"<annotation><size><width>32</width><height>64</height></size>{VOC_BOX}</annotation>"
    )
    raws, problems = scan_source("kaggle", tmp_path / "ok", "kaggle", CFG)
    assert problems == []
    assert (raws[0].width, raws[0].height) == (32, 64)
    assert raws[0].boxes[0].xc == pytest.approx(16 / 32) and raws[0].boxes[0].yc == pytest.approx(8 / 64)

    save_rotated(tmp_path / "raw" / "a.jpg")  # الـ XML على الصورة الخام (64×32): المربعات هتبقى غلط
    (tmp_path / "raw" / "a.xml").write_text(
        f"<annotation><size><width>64</width><height>32</height></size>{VOC_BOX}</annotation>"
    )
    raws, problems = scan_source("kaggle", tmp_path / "raw", "kaggle", CFG)
    assert raws == [] and [p.kind for p in problems] == [EXIF_ROTATED]


def test_exif_rotated_yolo_is_flagged(tmp_path):
    save_rotated(tmp_path / "images" / "a.jpg")
    (tmp_path / "labels").mkdir()
    (tmp_path / "labels" / "a.txt").write_text("0 0.5 0.5 0.2 0.2\n")
    (tmp_path / "data.yaml").write_text("names: ['50']\n")
    raws, problems = scan_source("roboflow", tmp_path, "roboflow", CFG)
    assert len(raws) == 1 and [p.kind for p in problems] == [EXIF_UNSURE]
