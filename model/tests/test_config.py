from pathlib import Path

import pytest

from ain_data.config import DEFAULT_CLASSES, ConfigError, load_classes, load_config, normalize_name

from .conftest import FIXTURE_CLASSES


def test_normalize_name():
    assert normalize_name("10_Front") == "10 front"
    assert normalize_name("  10 - front ") == "10 front"
    assert normalize_name("١٠ front") == "10 front"
    assert normalize_name("New__20") == "new 20"


def test_real_classes_table_loads_and_has_every_class():
    table = load_classes()
    assert table.ids == [
        "egp5_paper", "egp10_paper", "egp20_paper", "egp50_paper", "egp100_paper",
        "egp200_paper", "egp10_polymer", "egp20_polymer", "not_egp",
    ]
    mapped = {m.class_id for m in table.all_mappings() if not m.ignored}
    assert mapped == set(table.ids)
    # T10b: «مش فلوس مصرية» بييجي من صورنا بس، وكل فئة ليها اسم في صورنا (الـ id نفسه)
    assert {m.class_id for (source, _), m in table._by_source.items() if source != "ours" and not m.ignored} == set(table.ids) - {"not_egp"}
    assert all(table.resolve("ours", cid).class_id == cid for cid in table.ids)
    for value in (5, 10, 20, 50, 100, 200):  # كل فئة ورق ليها وش وضهر
        cid = f"egp{value}_paper"
        sides = {m.side for m in table.all_mappings() if m.class_id == cid}
        assert {"front", "back"} <= sides, cid


def test_real_classes_table_reviewed_names():
    """الأسامي اللي صاحب المشروع راجعها في T06: كلها متأكدة، وكلها ليها مصدر."""
    table = load_classes()
    assert all(m.confirmed for (source, _), m in table._by_source.items() if source in ("kaggle", "roboflow"))
    assert table._global == {}  # مفيش اسم عام يكسب على اسم مصدر
    # في Roboflow الأرقام رقم فئة مش قيمة الفلوس
    assert table.resolve("roboflow", "5").class_id == "egp200_paper"
    assert table.resolve("roboflow", "10").class_id == "egp50_paper"
    assert table.resolve("roboflow", "0").class_id == "egp10_paper"
    assert (table.resolve("roboflow", "12").class_id, table.resolve("roboflow", "13").class_id) == (
        "egp10_polymer", "egp20_polymer")
    assert table.resolve("roboflow", "8").side == "front" and table.resolve("roboflow", "1").side == "back"
    for value in (5, 10, 20, 50, 100, 200):
        for source in ("kaggle", "roboflow"):
            assert table.resolve(source, f"{value}Egp").class_id == f"egp{value}_paper"
    assert table.resolve("kaggle", "5") is None  # الأرقام لوحدها Roboflow بس
    assert table.resolve("kaggle", "12") is None  # Kaggle مفيهوش بلاستيك


def test_resolve_source_specific_wins(tmp_path):
    p = tmp_path / "c.yaml"
    p.write_text(
        """
classes:
  - {id: a, ar: أ, value: 10, material: paper}
  - {id: b, ar: ب, value: 10, material: polymer}
aliases:
  - {name: "10 new", class: a, side: unknown, confirmed: true}
  - {name: "10 new", class: b, side: front, confirmed: false, source: roboflow}
""",
        encoding="utf-8",
    )
    table = load_classes(p)
    assert table.resolve("kaggle", "10_NEW").class_id == "a"
    assert table.resolve("roboflow", "10 new").class_id == "b"
    assert table.resolve("kaggle", "nothing") is None


@pytest.mark.parametrize(
    "aliases, error",
    [
        ('- {name: "x", class: nope, side: unknown, confirmed: true}', "مش في classes"),
        ('- {name: "x", class: a, side: left, confirmed: true}', "side"),
        ('- {name: "x", class: a, side: unknown}', "confirmed"),
        ('- {name: "x", class: a, side: unknown, confirmed: "yes"}', "confirmed"),
        ('- {name: "x", class: a, confirmed: true}\n  - {name: "X", class: a, confirmed: true}', "متكرر"),
        ('- {name: "x", class: a, confirmed: true, source: "Web site"}', "اسم مصدر غلط"),
    ],
)
def test_bad_classes_table(tmp_path, aliases, error):
    p = tmp_path / "c.yaml"
    p.write_text(f"classes:\n  - {{id: a, ar: أ, value: 5, material: paper}}\naliases:\n  {aliases}\n", encoding="utf-8")
    with pytest.raises(ConfigError, match=error):
        load_classes(p)


def test_fixture_table_is_all_confirmed():
    assert all(m.confirmed for m in load_classes(FIXTURE_CLASSES).all_mappings())


def test_data_config_loads():
    cfg = load_config()
    assert 0 < cfg.ours_test_fraction < 1 and 0 < cfg.val_fraction < 1
    assert cfg.condition_words["folded"][0] == "state"
    assert set(cfg.condition_kinds) == {"light", "state", "hold", "angle", "background", "phone"}


def test_real_table_has_every_egycurrency_name():
    """T10: الـ 15 اسم اللي على صفحة egycurrency-detectron. الفكة والجنيه بيتشالوا لحد الجزء التاني."""
    table = load_classes(DEFAULT_CLASSES)
    expected = {
        "0.25 pound": None, "0.25 pound m": None, "0.50 pound": None, "0.50 pound m": None,
        "1 pound": None, "1 pound m": None,
        "5 pounds": "egp5_paper", "10 pound": "egp10_polymer", "10 pound new": "egp10_paper",  # «new» معكوس (الوقفة 2)
        "20 pounds": "egp20_paper", "20Egp": "egp20_paper", "50 pounds": "egp50_paper", "50Egp": "egp50_paper",
        "100 pounds": "egp100_paper", "200 pounds": "egp200_paper",
    }
    for name, class_id in expected.items():
        mapping = table.resolve("egycurrency", name)
        assert mapping is not None and mapping.class_id == class_id, name
    # اسم Roboflow القديم "5" (= ميتين) مابيتطبقش على المصدر الجديد
    assert table.resolve("egycurrency", "5") is None
    # صاحب المشروع راجع كل أسامي egycurrency بعينه في الوقفة 2 (T10)
    assert all(table.resolve("egycurrency", name).confirmed for name in expected)


def test_banha_and_m2riam_follow_gp_order():
    """T10: banha (0–11) وm2riam (0–13) نفس ترتيب gp، صاحب المشروع راجعهم بعينه في الوقفة 2."""
    table = load_classes(DEFAULT_CLASSES)
    for source, last in (("banha", 11), ("m2riam_new", 13), ("m2riam_dataset", 13)):
        for n in range(last + 1):
            mine, gp = table.resolve(source, str(n)), table.resolve("roboflow", str(n))
            assert mine.confirmed and (mine.class_id, mine.side) == (gp.class_id, gp.side), (source, n)
    assert table.resolve("banha", "12") is None  # banha مفيهوش بلاستيك
