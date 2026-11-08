"""اختبارات evaluate.py بنتايج وهمية (من غير موديل ولا صور)."""

from __future__ import annotations

import csv

import numpy as np

import pytest

import evaluate as ev

SETTINGS = {"iou_match": 0.5, "max_confident_wrong": 0.0, "min_band_accuracy": 0.5, "threshold_step": 0.1, "temporary_high": 0.9,
            "size_edges": [0.2, 0.4]}


def row(true, pred, conf, image="a.jpg", clean="1"):
    return {"image": image, "true_class": true, "pred_class": pred, "confidence": conf, "clean": clean}


def test_iou():
    assert ev.iou((0, 0, 1, 1), (0, 0, 1, 1)) == pytest.approx(1)
    assert ev.iou((0, 0, 1, 1), (2, 2, 3, 3)) == 0
    assert ev.iou((0, 0, 2, 1), (1, 0, 3, 1)) == pytest.approx(1 / 3)


def test_read_label_file(tmp_path):
    f = tmp_path / "a.txt"
    f.write_text("1 0.5 0.5 0.2 0.4\n\n", encoding="utf-8")
    [(cls, box)] = ev.read_label_file(f, ["egp5_paper", "egp10_paper"])
    assert cls == "egp10_paper"
    assert box == pytest.approx((0.4, 0.3, 0.6, 0.7))


def test_match_image_right_wrong_missed_and_background():
    truth = [("egp50_paper", (0, 0, 0.4, 0.4)), ("egp20_paper", (0.5, 0.5, 0.9, 0.9)), ("egp5_paper", (0, 0.6, 0.2, 0.9))]
    preds = [
        ("egp50_paper", 0.9, (0, 0, 0.4, 0.4)),  # صح
        ("egp200_paper", 0.7, (0.5, 0.5, 0.9, 0.9)),  # فئة غلط على ورقة
        ("egp100_paper", 0.6, (0.6, 0, 0.9, 0.3)),  # على حاجة مش فلوس
    ]
    rows = ev.match_image(truth, preds, 0.5)
    assert sorted(rows) == sorted(
        [
            ("egp50_paper", "egp50_paper", 0.9, 0.4),
            ("egp20_paper", "egp200_paper", 0.7, 0.4),
            ("background", "egp100_paper", 0.6, 0.0),
            ("egp5_paper", "none", 0.0, pytest.approx(0.2449, abs=1e-4)),  # ماشافهاش
        ]
    )


def test_match_image_one_note_two_boxes_counts_once():
    truth = [("egp50_paper", (0, 0, 1, 1))]
    preds = [("egp50_paper", 0.9, (0, 0, 1, 1)), ("egp20_paper", 0.3, (0, 0, 1, 1))]
    rows = ev.match_image(truth, preds, 0.5)
    assert ("egp50_paper", "egp50_paper", 0.9, 1.0) in rows
    assert ("background", "egp20_paper", 0.3, 0.0) in rows
    assert len(rows) == 2


def test_accuracy_100_with_confident_background_mistakes():
    """زي T06: كل الورق الحقيقي صح، بس فيه مربع واثق على حاجة مش فلوس."""
    rows = [row("a", "a", 0.95), row("b", "b", 0.9), row("background", "a", 0.5)]
    result = ev.evaluate(rows, SETTINGS, (0.3, True, 0.3))
    assert result["accuracy"] == 1.0
    assert result["confident_wrong"] == result["confident_wrong_background"] == 1


def test_counts_at_threshold():
    rows = [row("a", "a", 0.95), row("a", "b", 0.8), row("b", "b", 0.4), row("b", "none", 0.0), row("background", "a", 0.9)]
    assert ev.confident_wrong(rows, 0.85) == 1  # الـ background بس
    assert ev.confident_wrong(rows, 0.5) == 2
    assert ev.unsure(rows, 0.85) == 3  # 0.8 و0.4 وماشافهاش
    assert ev.unsure(rows, 0.3) == 1  # ماشافهاش بس (الـ background مش ورقة)


def test_suggest_high_is_lowest_threshold_with_no_confident_wrong():
    rows = [row("a", "a", 0.95), row("a", "b", 0.62), row("b", "b", 0.5), row("b", "b", 0.3)]
    assert ev.suggest_high(rows, 0.0, 0.1) == 0.7
    assert ev.suggest_high(rows, 0.25, 0.1) == 0.1  # غلطة واحدة من 4 مسموحة


def test_suggest_high_none_when_impossible():
    rows = [row("a", "b", 0.99), row("a", "a", 0.5)]
    assert ev.suggest_high(rows, 0.0, 0.1) is None


def test_suggest_low_walks_down_until_a_slice_fails():
    rows = [row("a", "a", 0.62), row("a", "a", 0.55), row("a", "b", 0.45), row("a", "a", 0.42),
            row("a", "b", 0.35), row("a", "b", 0.32), row("a", "a", 0.15)]
    # 0.6–0.7 صح · 0.5–0.6 صح · 0.4–0.5 صح 1 من 2 = النص · 0.3–0.4 صح 0 من 2 -> نقف، الواطي 0.4
    assert ev.suggest_low(rows, 0.7, 0.5, 0.1) == 0.4
    assert ev.suggest_low(rows, 0.7, 0.6, 0.1) == 0.5  # 0.4–0.5 مابقتش كفاية


def test_suggest_low_ignores_a_lucky_low_slice():
    # ورقة واحدة صح بالصدفة عند 0.12 مابتنزّلش الحد تحت الشرايح الغلط
    rows = [row("a", "a", 0.65), row("a", "b", 0.45), row("a", "b", 0.42), row("a", "a", 0.12)]
    assert ev.suggest_low(rows, 0.7, 0.5, 0.1) == 0.5  # 0.5–0.6 فاضية بتتعدّى


def test_suggest_low_edges():
    assert ev.suggest_low([row("a", "b", 0.65)], 0.7, 0.5, 0.1) == 0.7  # أول شريحة فشلت: الواطي = العالي
    assert ev.suggest_low([row("a", "a", 0.75)], 0.7, 0.5, 0.1) == 0.1  # فوق العالي مابيتحسبش، والفاضي بيتعدّى


def test_evaluate_and_confusion():
    rows = [row("a", "a", 0.95), row("a", "b", 0.62), row("b", "b", 0.9), row("b", "none", 0.0, "b.jpg")]
    result = ev.evaluate(rows, SETTINGS)
    assert result["high"] == 0.7 and result["high_found"]
    assert result["confident_wrong"] == 0
    assert result["unsure"] == 2
    assert result["accuracy"] == 0.5
    assert result["images"] == 2
    assert result["per_class"]["a"] == {"count": 2, "accuracy": 0.5, "confident_right": 0.5, "unsure": 0.5}
    assert result["temporary_high"] == 0.9  # الأعلى من المؤقت والمقترح
    assert (result["temporary_confident_wrong"], result["temporary_unsure"]) == (0, 2)
    assert result["confident_wrong_background"] == 0  # 0.90 نفسها مش «مش متأكد»
    true_labels, pred_labels, matrix = result["confusion"]
    assert true_labels == ["a", "b", "background"]
    assert pred_labels == ["a", "b", "none"]
    assert matrix == [[1, 1, 0], [0, 1, 1], [0, 0, 0]]


def test_cli_writes_report(tmp_path):
    pred = tmp_path / "predictions.csv"
    with open(pred, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["image", "true_class", "pred_class", "confidence", "clean"])
        w.writerows([["a.jpg", "egp50_paper", "egp50_paper", 0.97, 1], ["b.jpg", "egp50_paper", "egp20_paper", 0.99, 0]])
    out = tmp_path / "reports" / "metrics.md"
    assert ev.main(["--predictions", str(pred), "--out", str(out)]) == 0
    text = out.read_text(encoding="utf-8")
    assert "أرقام مبدئية" in text and "المراجعة (val)" in text
    assert "أصدق من T06" in text and "جوه مربع الورقة" in text
    assert "العشرين البلاستيك لسه ضعيف" in text  # صاحب المشروع طلبها في التقرير
    assert "اقتراح، مش قاعدة من التحليل" in text
    # الغلطة الواثقة (0.99) في صورة مش نضيفة، فالحد العالي من النضيفة لقى حد
    assert "مفيش حد بيحقق النسبة دي" not in text
    assert "## تفاصيل: النضيفة" in text and "## تفاصيل: كل صور المراجعة" in text
    assert "الحد العالي المؤقت (اللي في التطبيق): 0.90" in text and "الجزء التاني من T10" in text
    assert "المقارنة بموديل T06" not in text  # من غير --baseline
    assert "الدقة و«غلط وهو واثق» مش نفس الحاجة" in text
    assert "| egp50_paper |" in text


def test_by_size_splits_far_and_near_notes():
    rows = [
        {**row("a", "a", 0.95), "note_size": 0.1},
        {**row("a", "b", 0.5), "note_size": 0.15},
        {**row("a", "a", 0.95), "note_size": 0.3},
        {**row("a", "a", 0.95), "note_size": 0.6},
        {**row("background", "a", 0.95), "note_size": 0.0},  # مش ورقة: مابتتحسبش
    ]
    small, medium, large = ev.by_size(rows, 0.9, [0.2, 0.4])
    assert (small["count"], small["accuracy"], small["unsure"]) == (2, 0.5, 0.5)
    assert (medium["count"], large["count"]) == (1, 1)
    assert "بعيدة" in small["label"] and "قريبة" in large["label"]
    assert ev.by_size([row("a", "a", 0.9)], 0.9, [0.2, 0.4]) == []  # CSV قديم من غير note_size


def test_cli_compares_with_t06_on_the_same_images(tmp_path):
    def write(path, rows):
        with open(path, "w", newline="", encoding="utf-8") as f:
            w = csv.writer(f)
            w.writerow(["image", "true_class", "pred_class", "confidence", "clean", "note_size"])
            w.writerows(rows)

    new, old = tmp_path / "new.csv", tmp_path / "old.csv"
    write(new, [["a.jpg", "egp10_polymer", "egp10_polymer", 0.95, 1, 0.15], ["b.jpg", "egp50_paper", "egp50_paper", 0.97, 1, 0.5]])
    write(old, [["a.jpg", "egp10_polymer", "none", 0.0, 1, 0.15], ["b.jpg", "egp50_paper", "egp50_paper", 0.92, 1, 0.5]])
    out = tmp_path / "metrics.md"
    assert ev.main(["--predictions", str(new), "--baseline", str(old), "--out", str(out)]) == 0
    text = out.read_text(encoding="utf-8")
    assert "## المقارنة بموديل T06" in text and "في صالحه" in text
    assert "| الدقة (أول توقّع، من غير حد) | 50.0% | 100.0% |" in text
    assert "| الدقة: egp10_polymer | 0.0% | 100.0% |" in text
    assert "| «مش متأكد»: ورقة صغيرة (بعيدة): 0.00–0.20 | 100.0% | 0.0% |" in text
    assert "### حسب حجم الورقة في الصورة" in text


def test_evaluate_both_thresholds_come_from_clean_images():
    rows = [row("a", "a", 0.95), row("a", "a", 0.85), row("a", "b", 0.75, "leaky.jpg", clean="0")]
    clean, everything = ev.evaluate_both(rows, SETTINGS)
    assert clean["notes"] == 2 and everything["notes"] == 3
    assert clean["high"] == everything["high"] == 0.1  # الغلطة في الصورة اللي مش نضيفة مابتأثرش على الحد
    assert everything["confident_wrong"] == 1 and clean["confident_wrong"] == 0


def test_evaluate_both_without_clean_images_uses_everything(tmp_path):
    rows = [row("a", "a", 0.95, clean="0"), row("a", "b", 0.75, clean="0")]
    clean, everything = ev.evaluate_both(rows, SETTINGS)
    assert clean is None and everything["high"] == 0.8
    text = ev.write_report(clean, everything, SETTINGS, tmp_path / "m.md")
    assert "مفيش ولا ورقة نضيفة" in text and "## تفاصيل: النضيفة" not in text


def test_old_predictions_without_clean_column_count_as_clean():
    rows = [{"image": "a.jpg", "true_class": "a", "pred_class": "a", "confidence": 0.9}]
    clean, everything = ev.evaluate_both(rows, SETTINGS)
    assert clean["notes"] == 1


def test_same_note_on_another_background_is_not_clean(tmp_path):
    """نفس الورقة على خلفية مختلفة (ومقلوبة) = مش نضيفة؛ ورقة تانية = نضيفة."""
    from .conftest import pattern_image
    from PIL import Image

    note, other = pattern_image(1), pattern_image(2)

    def save(name, paper, seed):
        background = np.random.default_rng(seed).integers(0, 256, (128, 128), dtype=np.uint8)
        background[32:96, 32:96] = paper
        path = tmp_path / name
        Image.fromarray(background).convert("RGB").save(path, quality=95)
        return path

    box = [("x", (0.25, 0.25, 0.75, 0.75))]
    train = {"t.jpg": ev.crop_hashes(save("t.jpg", note, 10), box)}
    val = {
        "same.jpg": ev.crop_hashes(save("same.jpg", note[:, ::-1], 20), box),  # نفس الورقة مقلوبة، خلفية تانية
        "other.jpg": ev.crop_hashes(save("other.jpg", other, 10), box),  # ورقة تانية، نفس الخلفية
    }
    assert ev.clean_images(val, train, 8) == {"other.jpg"}
    assert ev.clean_images(val, {}, 8) == {"same.jpg", "other.jpg"}


def test_split_hashes_reads_images_and_labels(tmp_path):
    from PIL import Image

    (tmp_path / "images" / "val").mkdir(parents=True)
    (tmp_path / "labels" / "val").mkdir(parents=True)
    Image.new("RGB", (64, 32), (90, 90, 90)).save(tmp_path / "images" / "val" / "a.jpg")
    (tmp_path / "labels" / "val" / "a.txt").write_text("0 0.5 0.5 0.5 0.5\n0 0.2 0.2 0.1 0.1\n")
    hashes = ev.split_hashes(tmp_path, "val", ["egp5_paper"])
    assert list(hashes) == [str(tmp_path / "images" / "val" / "a.jpg")]
    assert len(hashes[str(tmp_path / "images" / "val" / "a.jpg")]) == 2


def test_cli_fails_without_notes(tmp_path):
    pred = tmp_path / "predictions.csv"
    pred.write_text("image,true_class,pred_class,confidence\na.jpg,background,egp5_paper,0.4\n", encoding="utf-8")
    assert ev.main(["--predictions", str(pred), "--out", str(tmp_path / "m.md")]) == 1


def test_real_config_has_evaluate_settings():
    s = ev.load_settings()
    assert 0 <= s["max_confident_wrong"] < 0.05
    assert 0 < s["min_band_accuracy"] <= 1
    assert 0 < s["iou_match"] < 1
    assert 0 < s["threshold_step"] < 0.5
    assert 0.5 < s["temporary_high"] < 1
    assert 0 <= s["clean_hash_max_distance"] < 64


# ---------- T10c: صورنا لوحدها، والفئات من غير داتا، والاختبار ----------


def write_manifest(path, files):
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["split", "dropped", "file", "source"])
        w.writerows([["val", "", name, source] for name, source in files.items()])
        w.writerow(["", "cross_copy", "", "banha"])  # صورة اتشالت: مالهاش اسم في الداتا


def test_sources_from_manifest_and_groups(tmp_path):
    manifest = tmp_path / "manifest.csv"
    write_manifest(manifest, {"ours1_ab12cd34_N1_20261031_001.jpg": "ours", "m2riam_new_aa_x.jpg": "m2riam_new"})
    sources = ev.sources_from_manifest(manifest)
    assert sources == {"ours1_ab12cd34_N1_20261031_001.jpg": "ours", "m2riam_new_aa_x.jpg": "m2riam_new"}
    assert ev.source_group("/d/images/val/ours1_ab12cd34_N1_20261031_001.jpg", sources) == ev.OURS_GROUP
    assert ev.source_group("/d/images/val/m2riam_new_aa_x.jpg", sources) == ev.READY_GROUP
    assert ev.source_group("/d/images/val/unknown.jpg", sources) is None


def test_by_source_section_uses_the_same_thresholds():
    rows = [row("egp50_paper", "egp50_paper", 0.95, "ours_a.jpg"), row("egp50_paper", "egp20_paper", 0.85, "ours_b.jpg"),
            row("egp5_paper", "egp5_paper", 0.99, "gp_c.jpg")]
    sources = {"ours_a.jpg": "ours", "ours_b.jpg": "ours", "gp_c.jpg": "roboflow"}
    clean, everything = ev.evaluate_both(rows, SETTINGS)
    lines = "\n".join(ev.by_source_section(rows, sources, SETTINGS, clean or everything))
    assert "## صورنا لوحدها والداتا الجاهزة لوحدها (T10c)" in lines
    assert "| الصور / الورق | 2 / 2 | 1 / 1 |" in lines
    assert "| رقم غلط وهو واثق (عند المؤقت 0.90) | 0 (0.0%) | 0 (0.0%) |" in lines
    assert "| «مش متأكد» من غير نت (عند المؤقت 0.90) | 1 (50.0%) | 0 (0.0%) |" in lines  # الغلطة تحت الحد
    assert "| الدقة (أول توقّع، من غير حد) | 50.0% | 100.0% |" in lines
    assert ev.by_source_section(rows, {}, SETTINGS, clean or everything) == []


def test_no_data_section_names_empty_classes(tmp_path):
    labels = tmp_path / "labels" / "train"
    labels.mkdir(parents=True)
    (labels / "a.txt").write_text("0 0.5 0.5 0.2 0.2\n1 0.5 0.5 0.2 0.2\n\n", encoding="utf-8")
    counts = ev.train_box_counts(labels, ["egp5_paper", "egp10_paper", "not_egp"])
    assert counts == {"egp5_paper": 1, "egp10_paper": 1, "not_egp": 0}
    text = "\n".join(ev.no_data_section(counts))
    assert "`not_egp`: 0 مربع تدريب" in text and "ماتعلّمهاش" in text and "بنفس الترتيب" in text
    assert ev.no_data_section({"egp5_paper": 3}) == []


def test_test_section_missing_and_present():
    missing = "\n".join(ev.test_section([], SETTINGS, 10))
    assert "الاختبار ناقص" in missing and "0.90 مؤقت" in missing
    rows = [row("egp50_paper", "egp50_paper", 0.95, f"t{i}.jpg") for i in range(3)]
    present = "\n".join(ev.test_section(rows, SETTINGS, 10))
    assert "الحد العالي المقترح من الاختبار" in present and "3 صورة بس (أقل من 10)" in present
    assert "الاختبار ناقص" in present  # أقل من 10 صور
    assert "أقل من 10" not in "\n".join(ev.test_section(rows, SETTINGS, 3))


def test_report_intro_and_extra_sections(tmp_path):
    rows = [row("egp50_paper", "egp50_paper", 0.95)]
    clean, everything = ev.evaluate_both(rows, SETTINGS)
    text = ev.write_report(clean, everything, SETTINGS, tmp_path / "m.md", intro=["# T10c", ""], extra=["## زيادة", ""])
    assert text.startswith("# T10c") and "الجزء الأول" not in text and "## زيادة" in text
    assert text.index("## زيادة") > text.index("## الملخص")


def test_cli_with_manifest(tmp_path):
    pred = tmp_path / "predictions.csv"
    with open(pred, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["image", "true_class", "pred_class", "confidence", "clean"])
        w.writerows([["/d/ours_a.jpg", "egp50_paper", "egp50_paper", 0.97, 1]])
    manifest = tmp_path / "manifest.csv"
    write_manifest(manifest, {"ours_a.jpg": "ours"})
    out = tmp_path / "metrics.md"
    assert ev.main(["--predictions", str(pred), "--manifest", str(manifest), "--out", str(out)]) == 0
    assert "صورنا لوحدها" in out.read_text(encoding="utf-8")
