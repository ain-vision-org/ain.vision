"""اختبارات evaluate.py بنتايج وهمية (من غير موديل ولا صور)."""

from __future__ import annotations

import csv

import pytest

import evaluate as ev

SETTINGS = {"iou_match": 0.5, "max_confident_wrong": 0.0, "min_band_accuracy": 0.5, "threshold_step": 0.1}


def row(true, pred, conf, image="a.jpg"):
    return {"image": image, "true_class": true, "pred_class": pred, "confidence": conf}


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
            ("egp50_paper", "egp50_paper", 0.9),
            ("egp20_paper", "egp200_paper", 0.7),
            ("background", "egp100_paper", 0.6),
            ("egp5_paper", "none", 0.0),  # ماشافهاش
        ]
    )


def test_match_image_one_note_two_boxes_counts_once():
    truth = [("egp50_paper", (0, 0, 1, 1))]
    preds = [("egp50_paper", 0.9, (0, 0, 1, 1)), ("egp20_paper", 0.3, (0, 0, 1, 1))]
    rows = ev.match_image(truth, preds, 0.5)
    assert ("egp50_paper", "egp50_paper", 0.9) in rows
    assert ("background", "egp20_paper", 0.3) in rows
    assert len(rows) == 2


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
    true_labels, pred_labels, matrix = result["confusion"]
    assert true_labels == ["a", "b", "background"]
    assert pred_labels == ["a", "b", "none"]
    assert matrix == [[1, 1, 0], [0, 1, 1], [0, 0, 0]]


def test_cli_writes_report(tmp_path):
    pred = tmp_path / "predictions.csv"
    with open(pred, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["image", "true_class", "pred_class", "confidence"])
        w.writerows([["a.jpg", "egp50_paper", "egp50_paper", 0.97], ["b.jpg", "egp50_paper", "egp20_paper", 0.99]])
    out = tmp_path / "reports" / "metrics.md"
    assert ev.main(["--predictions", str(pred), "--out", str(out)]) == 0
    text = out.read_text(encoding="utf-8")
    assert "أرقام مبدئية" in text and "المراجعة (val)" in text
    assert "أحلى بكتير من الحقيقة" in text and "متركّبة على خلفيات" in text
    assert "اقتراح، مش قاعدة من التحليل" in text
    assert "مفيش حد بيحقق النسبة دي" in text  # الغلطة ثقتها 0.99
    assert "| egp50_paper |" in text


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
