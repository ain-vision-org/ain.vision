"""T10: تخمين فئة الأسامي الجديدة (بيظهر في الوقفة 2 بس، عمره ما بيدخل التدريب لوحده)."""

import pytest

from ain_data.guess import guess, yaml_line


@pytest.mark.parametrize(
    "name, expected",
    [
        ("50Egp", "egp50_paper"), ("100 pounds", "egp100_paper"), ("عشرين جنيه", "egp20_paper"),
        ("200_front", "egp200_paper"), ("Two Hundred", "egp200_paper"), ("5LE", "egp5_paper"),
        ("10 pound new", "egp10_polymer"), ("20 plastic", "egp20_polymer"),
        ("0.25 pound", "ignore"), ("1 pound m", "ignore"), ("coin_1", "ignore"),
        ("5", None),  # رقم لوحده: غالبًا رقم فئة مش قيمة
        ("10 or 20", None),  # قيمتين: مش عارف
        ("dog", None),
    ],
)
def test_guess(name, expected):
    assert guess(name) == expected


def test_yaml_line_is_ready_for_classes_yaml():
    assert yaml_line("belal", "50Egp", "egp50_paper") == (
        '  - {name: "50Egp", source: belal, class: egp50_paper, side: unknown, confirmed: false}  # تخمين')
    assert "??? " not in yaml_line("banha", "3", None) and "class: ???" in yaml_line("banha", "3", None)
    assert yaml_line("x", "0.25 pound", "ignore").startswith('  - {name: "0.25 pound", source: x, confirmed: false}')
