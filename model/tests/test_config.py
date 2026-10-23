from pathlib import Path

import pytest

from ain_data.config import ConfigError, load_classes, load_config, normalize_name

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
    assert mapped == set(table.ids)  # كل فئة ليها اسم واحد على الأقل
    for value in (5, 10, 20, 50, 100, 200):  # كل فئة ورق ليها وش وضهر
        cid = f"egp{value}_paper"
        sides = {m.side for m in table.all_mappings() if m.class_id == cid}
        assert {"front", "back"} <= sides, cid


def test_real_classes_table_nothing_confirmed_yet():
    """الأسامي الحقيقية لسه ماتراجعتش (T06)، فكلها لازم تبقى مش متأكدة."""
    table = load_classes()
    assert all(not m.confirmed for m in table.all_mappings())
    for name in ("10 new", "20 new"):
        m = table.resolve("roboflow", name)
        assert m is not None and not m.confirmed
        assert "ورق بتصميم جديد" in m.note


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
        ('- {name: "x", class: a, confirmed: true, source: web}', "مصدر"),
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
