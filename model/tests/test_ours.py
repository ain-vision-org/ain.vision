"""T10b: صورنا من Drive (ain_data/ours.py). الصور والفيديوهات بتتولّد هنا في فولدر مؤقت."""

from __future__ import annotations

import os
import shutil
import weakref
from dataclasses import replace
from pathlib import Path

import numpy as np
import pytest
import yaml
from PIL import Image

from ain_data import ours
from ain_data.config import ConfigError, load_classes, load_config
from ain_data.convert import parse_ours_name, scan_source, to_items
from ain_data.ours import AUTO, DEFERRED, REVIEW, Detection, decide

OCFG = ours.load_ours_config()
TABLE = load_classes()
IDS = TABLE.ids
VALUES = {c.id: c.value for c in TABLE.classes}


def textured(seed: int, size=(64, 48)) -> np.ndarray:
    """صورة RGB فيها تفاصيل (مش مهزوزة)."""
    rng = np.random.default_rng(seed)
    small = rng.integers(0, 256, (size[1] // 4, size[0] // 4, 3), dtype=np.uint8)
    return np.asarray(Image.fromarray(small).resize(size, Image.NEAREST))


def touch(path: Path, data: bytes = b"x") -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    return path


# ---------- الإعدادات والفولدرات ----------


def test_config_loads_and_rejects_bad_thresholds(tmp_path):
    assert OCFG.min_conf <= OCFG.accept_conf and "coins" in OCFG.deferred and "not_egp" in OCFG.review_always
    text = Path(ours.DEFAULT_CONFIG).read_text(encoding="utf-8")
    bad = tmp_path / "bad.yaml"
    bad.write_text(text.replace("accept_conf: 0.60", "accept_conf: 0.10"), encoding="utf-8")
    with pytest.raises(ConfigError):
        ours.load_ours_config(bad)


def test_folder_names_from_drive():
    assert ours.folder_kind("egp50_paper - 50 جنيه", IDS) == "egp50_paper"
    assert ours.folder_kind("egp10_polymer - 10 جنيه بلاستيك", IDS) == "egp10_polymer"
    assert ours.folder_kind("mixed - مجمع", IDS) == "mixed"
    assert ours.folder_kind("coins - فكة", IDS) == "coins"
    assert ours.folder_kind("not_egp - مش مصري", IDS) == "not_egp"
    assert ours.folder_kind("test - اختبار", IDS) == "test"
    assert ours.folder_kind("egp50_paper", IDS) == "egp50_paper"
    assert ours.folder_kind("صور", IDS) is None
    assert ours.folder_kind("egp30_paper - 30", IDS) is None  # فئة مش موجودة


def test_scan_drive_reads_class_from_folder_and_marks_test(tmp_path):
    root = tmp_path / "تصوير الفلوس"
    touch(root / "صور" / "egp50_paper - 50 جنيه" / "IMG20261031214523.jpg")
    touch(root / "فيديو" / "egp10_polymer - 10 جنيه بلاستيك" / "VID_1.mp4")
    touch(root / "صور" / "mixed - مجمع" / "a.JPG")
    touch(root / "test - اختبار" / "egp100_paper - 100 جنيه" / "t1.jpg")
    touch(root / "test - اختبار" / "loose.jpg")  # اختبار من غير فولدر فئة: بيتراجع
    touch(root / "صور" / "قديم" / "x.jpg")  # فولدر مش معروف
    touch(root / "دليل التصوير.gdoc")
    touch(root / "صور" / ".hidden.jpg")
    media, skipped = ours.scan_drive(root, IDS, OCFG)
    got = {m.rel: (m.folder, m.test, m.is_video) for m in media}
    assert got == {
        "صور/egp50_paper - 50 جنيه/IMG20261031214523.jpg": ("egp50_paper", False, False),
        "فيديو/egp10_polymer - 10 جنيه بلاستيك/VID_1.mp4": ("egp10_polymer", False, True),
        "صور/mixed - مجمع/a.JPG": ("mixed", False, False),
        "test - اختبار/egp100_paper - 100 جنيه/t1.jpg": ("egp100_paper", True, False),
        "test - اختبار/loose.jpg": (None, True, False),
    }
    assert {rel for rel, _ in skipped} == {"صور/قديم/x.jpg", "دليل التصوير.gdoc"}
    with pytest.raises(ConfigError):
        ours.scan_drive(tmp_path / "مش موجود", IDS, OCFG)


def test_group_number_comes_from_the_file_content(tmp_path):
    """نفس الملف = نفس الرقم حتى لو اتنقل أو الفولدر اتغير اسمه (عشان مايترفعش على Roboflow تاني)."""
    a = touch(tmp_path / "صور/egp5_paper - 5/a.jpg", b"photo A")
    moved = touch(tmp_path / "صور/egp5_paper - 5 جنيه/renamed.jpg", b"photo A")
    b = touch(tmp_path / "صور/egp5_paper - 5/b.jpg", b"photo B")
    assert ours.file_group(a) == ours.file_group(moved)
    assert ours.file_group(a) != ours.file_group(b) and 0 <= ours.file_group(a) < 10**10
    media, _ = ours.scan_drive(tmp_path, IDS, OCFG)
    assert {m.rel: m.group for m in media}["صور/egp5_paper - 5/a.jpg"] == ours.file_group(a)


# ---------- التاريخ والاسم ----------


@pytest.mark.parametrize(
    "name, expected",
    [
        ("IMG20261031214523.jpg", "20261031"),
        ("20261031_134545.jpg", "20261031"),
        ("WIN_20261031_15_37_00_Pro.jpg", "20261031"),
        ("Image_20261031_0001.jpg", "20261031"),
        ("VID_20261101_101010.mp4", "20261101"),
    ],
)
def test_capture_date_from_file_name(name, expected):
    assert ours.capture_date(name, None, None) == (expected, True)


def test_capture_date_prefers_inside_the_file_then_name_then_drive_time():
    assert ours.capture_date("IMG20261031.jpg", "2026:11:02 10:00:00", None) == ("20261102", True)  # EXIF
    assert ours.capture_date("IMG_1234.MOV", "2026-10-30T18:01:02.000000Z", 1793000000) == ("20261030", True)  # فيديو
    # من غير تاريخ جوه الملف ولا في اسمه: تاريخ الملف على Drive، ومش متأكدين (غالبًا يوم الرفع)
    day, sure = ours.capture_date("IMG_1234.MOV", None, 1793000000)
    assert day is not None and sure is False
    assert ours.capture_date("IMG20261399.jpg", None, 1793000000)[1] is False  # تاريخ غلط في الاسم
    assert ours.capture_date("photo.jpg", None, None) == (None, False)


def test_video_creation_date_without_ffprobe_is_none(tmp_path, monkeypatch):
    monkeypatch.setenv("PATH", str(tmp_path))  # مفيش ffprobe
    assert ours.video_creation_date(touch(tmp_path / "v.mp4")) is None


def test_out_name_is_read_back_by_prepare_data():
    cfg = load_config()
    stem = ours.out_stem(1234567, "20261031", True, True, False, 7)
    assert stem == "N0001234567_20261031_test_007"
    assert parse_ours_name(stem, cfg) == ("1234567", "20261031", [], [], True, False)
    # نفس الاسم بعد ما Roboflow يغيّره (حروف صغيرة + _jpg.rf.<hash>)
    assert parse_ours_name(stem.lower(), cfg)[4] is True
    guessed = ours.out_stem(1, "20261107", False, False, False, 125)  # فريم الثانية 12.5، والتاريخ مش مضمون
    assert guessed == "N0000000001_20261107_dateguess_125"
    assert parse_ours_name(guessed, cfg)[3:] == ([], False, True)
    assert "ph-" not in ours.out_stem(1, "20261107", True, False, True, 1)  # مفيش اسم موبايل في الاسم


# ---------- تظبيط الصور ----------


def test_normalize_rotates_by_exif_shrinks_and_saves_without_exif(tmp_path):
    src = tmp_path / "in.jpg"
    img = Image.fromarray(textured(1, (2000, 1000)))
    exif = Image.Exif()
    exif[274] = 6  # Orientation: الموبايل كان واقف، فالصورة لازم تتلف
    exif[271] = "OPPO"  # Make
    exif[306] = "2026:10:31 21:45:23"
    exif.get_ifd(0x8825)[2] = (30.0, 2.0, 0.0)  # GPS: لازم مايطلعش في الصورة اللي بتترفع
    img.save(src, exif=exif)
    out, exif_date = ours.normalize_image(src, 1280)
    assert out.size == (640, 1280)  # اتلفّت (كانت 2000×1000) واتصغّرت لحد 1280
    assert exif_date == "2026:10:31 21:45:23"
    dst = tmp_path / "out" / "a.jpg"
    ours.save_jpeg(out, dst, 90)
    with Image.open(dst) as saved:
        assert dict(saved.getexif()) == {} and "exif" not in saved.info


def test_heic_photos_are_read(tmp_path):
    pillow_heif = pytest.importorskip("pillow_heif")
    src = tmp_path / "IMG_1.HEIC"
    pillow_heif.from_pillow(Image.fromarray(textured(2, (400, 300)))).save(src)
    out, _ = ours.normalize_image(src, 1280)
    assert out.size == (400, 300) and out.mode == "RGB"


# ---------- الفيديو ----------


def test_select_frames_drops_blurry_and_repeated_frames():
    sharp_a, sharp_b = textured(3, (320, 240)), textured(4, (320, 240))
    flat = np.full((240, 320, 3), 128, dtype=np.uint8)  # مفيهاش أي تفاصيل = زي المهزوزة
    frames = [(0.0, sharp_a), (0.5, sharp_a.copy()), (1.0, flat), (1.5, sharp_b), (2.0, sharp_a)]
    kept = ours.select_frames(frames, min_sharpness=30, dup_distance=6, max_frames=10)
    assert [t for t, _ in kept] == [0.0, 1.5, 2.0]  # التانية شبه الأولى، والتالتة مهزوزة


def test_select_frames_keeps_at_most_max_frames_spread_out():
    frames = [(i * 0.5, textured(100 + i, (160, 120))) for i in range(20)]
    kept = ours.select_frames(frames, min_sharpness=0, dup_distance=-1, max_frames=5)
    times = [t for t, _ in kept]
    assert len(times) == 5 and times[0] == 0.0 and times[-1] >= 8.0
    gaps = np.diff(times)
    assert gaps.min() >= 1.0  # متوزعين على الفيديو كله، مش ورا بعض


def test_select_frames_never_holds_many_frames_in_memory():
    """فيديو طويل: الفريمات اللي لسه في الذاكرة في نفس الوقت مابتزيدش عن 2 × max_frames (الذاكرة في Colab)."""
    refs, peak = [], [0]

    class Frame(np.ndarray):  # ndarray عادي، بس نقدر نعدّ اللي لسه عايش منه
        pass

    def frames():
        for i in range(400):
            f = textured(1000 + i, (64, 48)).view(Frame)
            refs.append(weakref.ref(f))
            peak[0] = max(peak[0], sum(r() is not None for r in refs))
            yield i * 0.5, f

    kept = ours.select_frames(frames(), min_sharpness=0, dup_distance=-1, max_frames=5)
    assert len(kept) == 5 and peak[0] <= 2 * 5 + 2
    assert kept[0][0] == 0.0 and kept[-1][0] > 150  # من أول الفيديو لآخره


def test_video_frames_every_half_second(tmp_path):
    cv2 = pytest.importorskip("cv2")
    path = tmp_path / "v.avi"
    writer = cv2.VideoWriter(str(path), cv2.VideoWriter_fourcc(*"MJPG"), 10, (64, 48))
    for i in range(30):  # 3 ثواني
        writer.write(textured(i))
    writer.release()
    times = [round(t, 2) for t, rgb in ours.iter_video_frames(path, 0.5)]
    assert times == [0.0, 0.5, 1.0, 1.5, 2.0, 2.5]
    assert [round(t, 2) for t, _ in ours.iter_video_frames(path, 0.5, max_seconds=1.0)] == [0.0, 0.5, 1.0]
    with pytest.raises(ValueError):
        list(ours.iter_video_frames(touch(tmp_path / "bad.mp4", b"not a video"), 0.5))


# ---------- المربعات من الموديل ----------


def det(cls, conf, xc=0.5):
    return Detection(cls, conf, xc, 0.5, 0.4, 0.3)


def test_one_clear_note_with_the_folder_value_is_auto():
    d = decide("egp50_paper", False, [det("egp50_paper", 0.9), det("egp5_paper", 0.1)], VALUES, OCFG)
    assert d.status == AUTO and [(b.class_id, b.conf) for b in d.boxes] == [("egp50_paper", 0.9)]


def test_paper_or_plastic_of_the_same_value_takes_the_folder_class():
    """الموديل قال 10 ورق والفولدر 10 بلاستيك: المربع من الموديل والفئة من الفولدر."""
    d = decide("egp10_polymer", False, [det("egp10_paper", 0.8)], VALUES, OCFG)
    assert d.status == AUTO and d.boxes[0].class_id == "egp10_polymer"


@pytest.mark.parametrize(
    "dets, reason",
    [
        ([], ours.R_NONE),
        ([det("egp50_paper", 0.1)], ours.R_NONE),  # أقل من min_conf = مش ورقة
        ([det("egp50_paper", 0.9), det("egp50_paper", 0.8, xc=0.2)], ours.R_MANY),
        ([det("egp50_paper", 0.4)], ours.R_UNSURE),
        ([det("egp100_paper", 0.95)], ours.R_VALUE),
    ],
)
def test_unclear_photos_go_to_review(dets, reason):
    d = decide("egp50_paper", False, dets, VALUES, OCFG)
    assert (d.status, d.reason) == (REVIEW, reason)


def test_review_starts_from_the_folder_class_when_there_is_one_note():
    d = decide("egp50_paper", False, [det("egp100_paper", 0.95)], VALUES, OCFG)
    assert [b.class_id for b in d.boxes] == ["egp50_paper"]
    many = decide("egp50_paper", False, [det("egp50_paper", 0.9), det("egp100_paper", 0.8, 0.2)], VALUES, OCFG)
    assert [b.class_id for b in many.boxes] == ["egp50_paper", "egp100_paper"]  # كذا ورقة: زي ما الموديل قال


def test_test_mixed_not_egp_always_reviewed_and_coins_deferred():
    clear = [det("egp50_paper", 0.95)]
    assert (decide("egp50_paper", True, clear, VALUES, OCFG).reason) == ours.R_TEST
    assert decide("mixed", False, clear, VALUES, OCFG).reason == ours.R_ALWAYS
    not_egp = decide("not_egp", False, clear, VALUES, OCFG)
    assert not_egp.reason == ours.R_ALWAYS and not_egp.boxes[0].class_id == "not_egp"
    assert decide(None, True, clear, VALUES, OCFG).reason == ours.R_NO_FOLDER_CLASS
    assert decide("coins", False, clear, VALUES, OCFG).status == DEFERRED
    assert decide("coins", True, clear, VALUES, OCFG).status == DEFERRED


# ---------- الكتابة ----------


def test_write_yolo_is_read_by_prepare_data_as_ours(tmp_path):
    root = tmp_path / "ours_auto"
    img = Image.fromarray(textured(5, (320, 240)))
    stem = ours.out_stem(42, "20261031", True, False, False, 1)
    ours.write_yolo(root, stem, img, [Detection("egp20_polymer", 0.9, 0.5, 0.5, 0.4, 0.3)], IDS, 90)
    cfg = load_config()
    raws, problems = scan_source("ours", root, "ours", cfg)
    assert problems == []
    items, problems = to_items(raws, TABLE, cfg)
    assert problems == []
    (item,) = items
    assert [b.class_id for b in item.boxes] == ["egp20_polymer"]
    assert (item.note_id, item.date, item.forced_test) == ("42", "20261031", False)
    assert yaml.safe_load((root / "data.yaml").read_text(encoding="utf-8"))["names"] == IDS


def test_voc_xml_has_class_names_and_pixel_boxes():
    xml = ours.voc_xml("a&b.jpg", 1000, 500, [Detection("egp50_paper", 0.9, 0.5, 0.5, 0.2, 0.4)])
    assert "<filename>a&amp;b.jpg</filename>" in xml and "<name>egp50_paper</name>" in xml
    assert "<xmin>400</xmin><ymin>150</ymin><xmax>600</xmax><ymax>350</ymax>" in xml
    assert "<object>" not in ours.voc_xml("e.jpg", 10, 10, [])


def test_registry_remembers_uploads(tmp_path):
    reg = tmp_path / "drive" / "roboflow_uploaded.csv"
    assert ours.read_registry(reg) == set()
    ours.add_to_registry(reg, [{"stem": "N1_20261031_001", "reason": "no_note", "folder": "egp5_paper"}])
    ours.add_to_registry(reg, [{"stem": "N2_20261031_001", "reason": "test", "folder": "egp5_paper"}])
    assert ours.read_registry(reg) == {"N1_20261031_001", "N2_20261031_001"}


def test_reviewed_download_drops_coins_and_lists_our_names(tmp_path):
    root = tmp_path / "rf"
    for split, stem in [("train", "n0000000001_20261031_dateguess_001_jpg.rf.abc"),
                        ("valid", "N0000000002_20261031_coins_001_jpg.rf.def"),
                        ("test", "N0000000003_20261105_test_001_jpg.rf.ghi")]:
        touch(root / split / "images" / f"{stem}.jpg")
        touch(root / split / "labels" / f"{stem}.txt", b"0 0.5 0.5 0.2 0.2\n")
    touch(root / "train" / "images" / "IMG_9.jpg")  # صورة مش من النوت بوك (اترفعت بالإيد)
    assert ours.remove_tokens(root, ours.COINS_WORD, OCFG.image_extensions) == 1
    assert not (root / "valid" / "labels" / "N0000000002_20261031_coins_001_jpg.rf.def.txt").exists()
    assert ours.reviewed_stems(root, OCFG.image_extensions) == {
        "n0000000001_20261031_dateguess_001", "n0000000003_20261105_test_001"}


def test_test_coverage_says_what_is_missing():
    msgs = ours.test_coverage({"egp5_paper": 10, "egp50_paper": 3}, ["egp5_paper", "egp50_paper", "not_egp"], 10,
                              skip=("not_egp",))
    assert msgs == ["الاختبار ناقص: egp50_paper فيها 3 صورة اختبار من 10"]
    assert ours.test_coverage({"a": 12}, ["a"], 10) == []


def test_test_counts_from_manifest(tmp_path):
    path = tmp_path / "manifest.csv"
    path.write_text(
        "split,dropped,boxes\n"
        "test,,egp5_paper:unknown;egp5_paper:unknown\n"  # ورقتين من نفس الفئة = صورة واحدة
        "test,,egp5_paper:unknown;egp50_paper:unknown\n"
        "train,,egp50_paper:unknown\n"
        ",test_copy,egp50_paper:unknown\n",
        encoding="utf-8",
    )
    assert ours.test_counts_from_manifest(path) == {"egp5_paper": 2, "egp50_paper": 1}


# ---------- النسخة المتراجعة: فئة الفولدر بتكسب على الـ Auto Label ----------


def roboflow_export(root: Path, names, labels: dict[str, str]) -> Path:
    """نسخة Roboflow وهمية: data.yaml بالأسامي، وصورة + ملف مربعات لكل اسم (بأسامي Roboflow _jpg.rf.<hash>)."""
    (root / "data.yaml").parent.mkdir(parents=True, exist_ok=True)
    (root / "data.yaml").write_text(yaml.safe_dump({"names": names, "nc": len(names), "train": "train/images"}),
                                    encoding="utf-8")
    for i, (stem, text) in enumerate(labels.items()):
        img = root / "train" / "images" / f"{stem}_jpg.rf.{i:04x}.jpg"
        img.parent.mkdir(parents=True, exist_ok=True)
        Image.fromarray(textured(i, (64, 48))).save(img)
        if text is not None:
            label = root / "train" / "labels" / f"{img.stem}.txt"
            label.parent.mkdir(parents=True, exist_ok=True)
            label.write_text(text, encoding="utf-8")
    return root


def labels_of(root: Path, stem: str) -> list[str]:
    (label,) = (root / "train" / "labels").glob(f"{stem}_jpg.rf.*.txt")
    return label.read_text(encoding="utf-8").splitlines()


def test_folder_class_wins_over_auto_label_values(tmp_path):
    """صورة من فولدر عملة واحدة: كل مربعاتها بتاخد فئة الفولدر (المربع نفسه زي ما هو).
    مجمع واختبار ومش مصري وNull والصور اللي مش مننا: زي ما اتراجعت."""
    root = roboflow_export(tmp_path / "rf", ["egp10_paper", "egp50_paper", "egp100_paper"], {
        "N0000000001_20261031_001": "0 0.5 0.5 0.4 0.3\n",  # فولدر 10 بلاستيك، الـ Auto Label قال 10 ورق
        "N0000000002_20261031_001": "1 0.3 0.5 0.2 0.2\n2 0.7 0.5 0.2 0.2\n",  # فولدر 50، مربعين
        "N0000000003_20261031_001": "1 0.3 0.5 0.2 0.2\n2 0.7 0.5 0.2 0.2\n",  # مجمع
        "N0000000004_20261105_test_001": "2 0.5 0.5 0.4 0.3\n",  # اختبار
        "N0000000005_20261031_001": "",  # Null من فولدر عملة
        "IMG_9": "0 0.5 0.5 0.4 0.3\n",  # اترفعت بالإيد
    })
    folder_of = {"n0000000001_20261031_001": "egp10_polymer", "n0000000002_20261031_001": "egp50_paper",
                 "n0000000005_20261031_001": "egp20_paper"}
    known = set(folder_of) | {"n0000000003_20261031_001", "n0000000004_20261105_test_001"}
    result = ours.force_folder_class(root, folder_of, known, OCFG.image_extensions)

    names = yaml.safe_load((root / "data.yaml").read_text(encoding="utf-8"))["names"]
    assert names == ["egp10_paper", "egp50_paper", "egp100_paper", "egp10_polymer"]  # اتزوّدت في الآخر بس
    assert yaml.safe_load((root / "data.yaml").read_text(encoding="utf-8"))["nc"] == 4
    assert labels_of(root, "N0000000001_20261031_001") == ["3 0.5 0.5 0.4 0.3"]
    assert labels_of(root, "N0000000002_20261031_001") == ["1 0.3 0.5 0.2 0.2", "1 0.7 0.5 0.2 0.2"]
    assert labels_of(root, "N0000000003_20261031_001") == ["1 0.3 0.5 0.2 0.2", "2 0.7 0.5 0.2 0.2"]  # مجمع
    assert labels_of(root, "N0000000004_20261105_test_001") == ["2 0.5 0.5 0.4 0.3"]  # اختبار
    assert labels_of(root, "N0000000005_20261031_001") == []  # Null
    assert labels_of(root, "IMG_9") == ["0 0.5 0.5 0.4 0.3"]
    assert result.changed == {"egp10_polymer": 1, "egp50_paper": 1}
    assert result.boxes == {"egp10_polymer": 1, "egp50_paper": 2}
    assert result.many_boxes == ["n0000000002_20261031_001"]
    assert (result.null, result.not_ours) == (["n0000000005_20261031_001"], 1)


def test_forced_export_is_read_by_prepare_data_as_ours(tmp_path):
    root = roboflow_export(tmp_path / "rf", {0: "egp10_paper", 1: "egp50_paper"},  # Roboflow ساعات بيكتبها dict
                           {"N0000000001_20261031_001": "0 0.5 0.5 0.4 0.3\n"})
    ours.force_folder_class(root, {"n0000000001_20261031_001": "egp10_polymer"}, set(), OCFG.image_extensions)
    cfg = load_config()
    raws, _ = scan_source("ours", root, "ours", cfg)
    items, problems = to_items(raws, TABLE, cfg)
    assert [b.class_id for it in items for b in it.boxes] == ["egp10_polymer"] and problems == []


def test_force_folder_class_without_names_file_stops(tmp_path):
    (tmp_path / "rf").mkdir()
    with pytest.raises(ConfigError):
        ours.force_folder_class(tmp_path / "rf", {}, set(), OCFG.image_extensions)


def test_single_folder_of_only_one_class_folder_photos():
    records = [
        {"stem": "N1_20261031_001", "folder": "egp50_paper", "test": False},
        {"stem": "N2_20261031_001", "folder": "mixed", "test": False},
        {"stem": "N3_20261031_001", "folder": "not_egp", "test": False},
        {"stem": "N4_20261105_test_001", "folder": "egp50_paper", "test": True},
        {"stem": "N5_20261031_001", "folder": "coins", "test": False},
        {"stem": "N6_20261031_001", "folder": None, "test": True},
        # نفس الملف في فولدرين (الاسم من المحتوى): مش عارفين أنهي صح، فمابيتغيرش
        {"stem": "N7_20261031_001", "folder": "egp50_paper", "test": False},
        {"stem": "N7_20261031_001", "folder": "mixed", "test": False},
        {"stem": "N8_20261031_001", "folder": "egp10_polymer", "test": False},
        {"stem": "N8_20261031_001", "folder": "egp10_polymer", "test": False},  # نفس الملف مرتين في نفس الفولدر: عادي
    ]
    assert ours.single_folder_of(records, IDS, OCFG.review_always) == {
        "n1_20261031_001": "egp50_paper", "n8_20261031_001": "egp10_polymer"}


def test_augmented_copies_are_listed_once(tmp_path):
    """Roboflow ممكن ينزّل كذا نسخة من نفس الصورة: اسمها يتطبع مرة واحدة."""
    root = tmp_path / "rf"
    roboflow_export(root, ["egp50_paper"], {"N0000000001_20261031_001": "0 0.3 0.5 0.2 0.2\n0 0.7 0.5 0.2 0.2\n"})
    img = next((root / "train" / "images").glob("*.jpg"))
    shutil.copy(img, img.with_name("N0000000001_20261031_001_jpg.rf.ffff.jpg"))
    label = next((root / "train" / "labels").glob("*.txt"))
    shutil.copy(label, label.with_name("N0000000001_20261031_001_jpg.rf.ffff.txt"))
    result = ours.force_folder_class(root, {"n0000000001_20261031_001": "egp50_paper"}, set(), OCFG.image_extensions)
    assert result.many_boxes == ["n0000000001_20261031_001"] and result.boxes == {"egp50_paper": 4}
