from dataclasses import replace

import numpy as np
from PIL import Image

from ain_data.config import load_classes, load_config
from ain_data.convert import Box, Item, scan_source, to_items
from ain_data.dedup import hash_variants
from ain_data.report import build_report
from ain_data.split import cross_source_copies, direct_neighbours, threshold_sweep
from ain_data.split import DROP_CROSS_COPY, DROP_LEAK, DROP_TEST_COPY, DROP_TEST_DAY, DROP_UNNAMED, TEST, TRAIN, VAL, make_split, verify_split

from .conftest import FIXTURE_CLASSES, pattern_image

# الاختبارات القديمة (T05/T10a) على الاختيار العشوائي للاختبار؛ وضع فولدر الاختبار (T10b) ليه اختبارات لوحده
CFG = replace(load_config(), test_from_folder=False)


def fixture_items(sources):
    table = load_classes(FIXTURE_CLASSES)
    raws = []
    for name in ("kaggle", "roboflow", "ours"):
        raws += scan_source(name, sources / name, name, CFG)[0]
    items = to_items(raws, table, CFG)[0]
    return sorted(items, key=lambda it: it.key)


def by_name(items, result, part):
    keys = [it.key for it in items if part in it.key]
    assert keys, part
    return {result.split.get(k) or result.dropped.get(k) for k in keys}


def test_fixture_split_has_no_shared_note_or_similar_images(sources):
    items = fixture_items(sources)
    result = make_split(items, CFG)
    assert verify_split(items, result) == []
    # نسخ Roboflow لنفس الأصل (كانت في train وvalid وtest عندهم) في قسم واحد
    assert len(by_name(items, result, "IMG_001_")) == 1
    # نفس الصورة في Kaggle وRoboflow: نسخة واحدة بس بتفضل (من غير ترتيب: بالاسم، فـ kaggle)
    assert by_name(items, result, "IMG_005_") == {DROP_CROSS_COPY}
    assert by_name(items, result, "kaggle/k04") <= {TRAIN, VAL}
    # نفس الورقة N005 مرتين (واحدة متصغّرة)، والنسخة المقلوبة منها في Roboflow
    n005 = by_name(items, result, "N005_")
    assert len(n005) == 1
    assert by_name(items, result, "IMG_013_") == {DROP_CROSS_COPY}  # صورنا دايمًا الأقوى
    # الورقة N003 متصوّرة يومين، والورقة N004 في اليوم التاني: مع بعض
    assert by_name(items, result, "N003_") == by_name(items, result, "N004_")


def test_fixture_test_is_ours_only_and_other_days(sources):
    items = fixture_items(sources)
    result = make_split(items, CFG)
    test = [it for it in items if result.split.get(it.key) == TEST]
    assert test, "لازم يبقى فيه اختبار"
    assert {it.source for it in test} == {"ours"}
    test_days = {it.date for it in test}
    test_notes = {it.note_id for it in test}
    for it in items:
        if it.source == "ours" and result.split.get(it.key) in (TRAIN, VAL):
            assert it.date not in test_days and it.note_id not in test_notes
    # كل فئة بلاستيك ليها صور في الاختبار وفي التدريب
    for cid in ("egp10_polymer", "egp20_polymer"):
        splits = {result.split.get(it.key) for it in items if cid in it.class_ids}
        assert {TEST, TRAIN} <= splits, cid
    # الصورة اللي اسمها مش بالشكل بتتشال لما يبقى فيه اختبار (ممكن تبقى نفس ورقة اختبار)
    assert by_name(items, result, "IMG_9999") == {DROP_UNNAMED}


def test_split_is_deterministic(sources):
    items = fixture_items(sources)
    assert make_split(items, CFG).split == make_split(items, CFG).split


def test_verify_catches_broken_splits(sources):
    items = fixture_items(sources)
    good = make_split(items, CFG)

    def broken(**moves):
        r = replace(good, split=dict(good.split))
        for part, split in moves.items():
            for it in items:
                if part in it.key:
                    r.split[it.key] = split
        return verify_split(items, r)

    copy = next(it.key for it in items if "IMG_001_jpg.rf.a3" in it.key)
    r = replace(good, split=dict(good.split))
    r.split[copy] = VAL if good.split[copy] != VAL else TRAIN
    assert any("أصل Roboflow" in p for p in verify_split(items, r))

    assert any("مش من صورنا" in p for p in broken(k01=TEST))

    note_photo = next(it.key for it in items if "N005_20261110_day_crumpled_hand_02" in it.key)
    r = replace(good, split=dict(good.split))
    r.split[note_photo] = VAL if good.split[note_photo] != VAL else TRAIN
    problems = verify_split(items, r)
    assert any("الورقة 5" in p for p in problems)
    assert any("شبه بعض" in p for p in problems)

    # صورة لينا في يوم اختبار وهي في التدريب
    test_item = next(it for it in items if good.split.get(it.key) == TEST)
    other = next(it for it in items if it.source == "ours" and good.split.get(it.key) == TRAIN and it.note_id)
    items2 = [replace(it, date=test_item.date) if it is other else it for it in items]
    assert any("يوم اختبار" in p for p in verify_split(items2, good))

    r = replace(good, split={k: v for k, v in good.split.items() if "k01" not in k})
    assert any("مالهاش قسم" in p for p in verify_split(items, r))


def make_item(key, source, pattern, variant="same", cls="a", note=None, date=None):
    thumb = np.asarray(Image.fromarray(pattern_image(pattern, variant)).resize((32, 32), Image.BILINEAR))
    return Item(
        key=key, source=source, root_label=source, path=None, rel=key, thumb=thumb,
        boxes=[Box(cls, "unknown", 0.5, 0.5, 0.5, 0.5)], note_id=note, date=date,
    )


def test_ready_copy_of_our_photo_is_dropped_ours_stays():
    items = sorted(
        [
            make_item("ours/n1", "ours", 1, note="1", date="20261101"),
            make_item("ours/n2", "ours", 2, note="2", date="20261102"),
            make_item("roboflow/r1", "roboflow", 1, "mirror"),
            make_item("roboflow/r2", "roboflow", 2, "bright"),
            make_item("roboflow/r3", "roboflow", 3),
        ],
        key=lambda it: it.key,
    )
    result = make_split(items, replace(CFG, ours_test_fraction=0.5))
    assert verify_split(items, result) == []
    assert result.dropped == {"roboflow/r1": DROP_CROSS_COPY, "roboflow/r2": DROP_CROSS_COPY}
    assert len([k for k in ("ours/n1", "ours/n2") if result.split[k] == TEST]) == 1
    assert result.split["roboflow/r3"] in (TRAIN, VAL)


def test_cross_source_copy_keeps_the_stronger_source_only():
    """T10: نفس الصورة في مصدر قوي وإضافي: نسخة القوي بتفضل. ونسخ نفس المصدر (augmentation) مابتتشالش."""
    items = sorted(
        [
            make_item("banha/a", "banha", 1),
            make_item("extra/a", "extra", 1, "bright"),
            make_item("extra/a2", "extra", 1, "mirror"),
            make_item("roboflow/b", "roboflow", 2),
            make_item("roboflow/b2", "roboflow", 2, "rot90"),
            make_item("extra/c", "extra", 3),
        ],
        key=lambda it: it.key,
    )
    rank = {"roboflow": 0, "banha": 1, "extra": 2}
    result = make_split(items, CFG, rank)
    assert verify_split(items, result) == []
    assert result.dropped == {"extra/a": DROP_CROSS_COPY, "extra/a2": DROP_CROSS_COPY}
    assert result.split["roboflow/b"] == result.split["roboflow/b2"]  # نفس المصدر: الاتنين فضلوا
    # لو الإضافي هو الأقوى: نسخة banha هي اللي بتتشال
    flipped = make_split(items, CFG, {"extra": 0, "banha": 1, "roboflow": 2})
    assert flipped.dropped == {"banha/a": DROP_CROSS_COPY}


def test_cross_source_copy_by_roboflow_origin_even_when_the_hash_differs():
    """نفس الصورة الأصلية (X_jpg.rf.*) في مصدرين بـ augmentation مختلف: نسخة القوي بس بتفضل."""
    items = sorted(
        [
            replace(make_item("gp/IMG_7_jpg.rf.a", "gp", 1), origin="gp:img_7"),
            replace(make_item("fork/IMG_7_jpg.rf.b", "fork", 5), origin="fork:img_7"),  # بصمة مختلفة خالص
            replace(make_item("fork/IMG_8_jpg.rf.c", "fork", 6), origin="fork:img_8"),
        ],
        key=lambda it: it.key,
    )
    result = make_split(items, CFG, {"gp": 0, "fork": 1})
    assert result.dropped == {"fork/IMG_7_jpg.rf.b": DROP_CROSS_COPY}


def test_all_ours_on_one_day_gives_no_test_and_a_warning():
    items = [make_item(f"ours/n{i}", "ours", i, note=str(i), date="20261101") for i in range(1, 5)]
    result = make_split(items, CFG)
    assert TEST not in result.split.values()
    assert any("يوم لوحده" in w for w in result.warnings)


def test_class_keeps_training_photos():
    """فئة ليها ورقة واحدة بس ماتروحش الاختبار كلها."""
    items = sorted(
        [
            make_item("ours/x1", "ours", 1, cls="x", note="1", date="20261101"),
            make_item("ours/y1", "ours", 2, cls="y", note="2", date="20261102"),
            make_item("ours/y2", "ours", 3, cls="y", note="3", date="20261103"),
        ],
        key=lambda it: it.key,
    )
    result = make_split(items, replace(CFG, ours_test_fraction=0.9))
    assert result.split["ours/x1"] != TEST
    assert TEST in {result.split["ours/y1"], result.split["ours/y2"]}
    assert TRAIN in {result.split["ours/y1"], result.split["ours/y2"]}


def test_test_keeps_one_copy_per_photo():
    """Roboflow augmentation لصورنا: الاختبار فيه نسخة واحدة بس."""
    items = sorted(
        [
            replace(make_item("ours/a_jpg.rf.1", "ours", 1, note="1", date="20261101"), origin="ours:a"),
            replace(make_item("ours/a_jpg.rf.2", "ours", 1, "rot90", note="1", date="20261101"), origin="ours:a"),
            replace(make_item("ours/a_jpg.rf.3", "ours", 4, note="1", date="20261101"), origin="ours:a"),
            make_item("ours/b", "ours", 1, "bright", note="1", date="20261101"),  # شبهها من غير نفس الأصل
            make_item("ours/c", "ours", 2, note="2", date="20261102"),
            make_item("roboflow/r", "roboflow", 3),
        ],
        key=lambda it: it.key,
    )
    result = make_split(items, replace(CFG, ours_test_fraction=0.5))
    assert verify_split(items, result) == []
    in_test = [k for k, v in result.split.items() if v == TEST]
    copies = [k for k, v in result.dropped.items() if v == DROP_TEST_COPY]
    if "ours/c" in in_test:
        assert in_test == ["ours/c"] and copies == []
    else:
        assert in_test == ["ours/a_jpg.rf.1"]
        assert sorted(copies) == ["ours/a_jpg.rf.2", "ours/a_jpg.rf.3", "ours/b"]

    broken = replace(result, split=dict(result.split), dropped={})
    for k in ("ours/a_jpg.rf.1", "ours/a_jpg.rf.2", "ours/a_jpg.rf.3", "ours/b"):
        broken.split[k] = TEST
    problems = verify_split(items, broken)
    assert any("في الاختبار 3 مرات" in p for p in problems)
    assert any("شبه بعض في الاختبار" in p for p in problems)


def test_unnamed_ours_kept_when_there_is_no_test():
    items = [make_item("ours/IMG_1", "ours", 1), make_item("roboflow/r", "roboflow", 2)]
    result = make_split(items, CFG)
    assert result.dropped == {} and result.split["ours/IMG_1"] in (TRAIN, VAL)


# ---------- T10b: الاختبار من فولدر «test - اختبار» على Drive ----------

FOLDER_CFG = replace(CFG, test_from_folder=True)


def test_default_config_takes_the_test_from_the_drive_folder():
    assert load_config().test_from_folder is True


def test_folder_mode_test_is_exactly_the_test_folder_photos():
    """الاختبار = صور فولدر الاختبار بس (مش عشوائي)، وصورنا التانية في نفس اليوم بتتشال، والباقي تدريب ومراجعة."""
    items = sorted(
        [
            replace(make_item("ours/t1", "ours", 1, note="101", date="20261105"), forced_test=True),
            replace(make_item("ours/t2", "ours", 2, cls="b", note="102", date="20261105"), forced_test=True),
            make_item("ours/same_day", "ours", 3, note="103", date="20261105"),  # مش من الفولدر بس نفس اليوم
            make_item("ours/n4", "ours", 4, note="104", date="20261031"),
            make_item("ours/n5", "ours", 5, cls="b", note="105", date="20261101"),
            make_item("roboflow/r", "roboflow", 6),
        ],
        key=lambda it: it.key,
    )
    result = make_split(items, FOLDER_CFG)
    assert verify_split(items, result) == []
    assert sorted(k for k, v in result.split.items() if v == TEST) == ["ours/t1", "ours/t2"]
    assert result.dropped == {"ours/same_day": DROP_TEST_DAY}
    for key in ("ours/n4", "ours/n5", "roboflow/r"):
        assert result.split[key] in (TRAIN, VAL)


def test_folder_mode_without_test_photos_continues_with_a_warning():
    """لحد ما فولدر الاختبار يتملي: التقسيم بيكمّل من غير اختبار ويقول كده (مش بيختار اختبار عشوائي)."""
    items = [make_item(f"ours/n{i}", "ours", i, note=str(i), date=f"2026110{i}") for i in range(1, 5)]
    result = make_split(items, FOLDER_CFG)
    assert TEST not in result.split.values()
    assert any("مفيش صور اختبار" in w for w in result.warnings)
    assert verify_split(items, result) == []


def test_folder_mode_same_note_as_a_test_photo_is_dropped_from_training():
    """صورة تدريب شبه صورة اختبار (نفس الورقة) بتتشال عشان الاختبار يفضل نضيف، حتى في وضع الفولدر."""
    items = sorted(
        [
            replace(make_item("ours/t1", "ours", 1, note="101", date="20261105"), forced_test=True),
            make_item("ours/n1", "ours", 1, "bright", note="201", date="20261031"),
            make_item("ours/n2", "ours", 2, note="202", date="20261031"),
        ],
        key=lambda it: it.key,
    )
    result = make_split(items, FOLDER_CFG)
    assert result.split["ours/t1"] == TEST
    assert result.dropped == {"ours/n1": DROP_LEAK}
    assert verify_split(items, result) == []


def test_verify_catches_a_test_folder_photo_in_training():
    items = sorted(
        [
            replace(make_item("ours/t1", "ours", 1, note="101", date="20261105"), forced_test=True),
            make_item("ours/n2", "ours", 2, note="202", date="20261031"),
        ],
        key=lambda it: it.key,
    )
    result = make_split(items, FOLDER_CFG)
    result.split["ours/t1"], result.split["ours/n2"] = TRAIN, TEST
    problems = verify_split(items, result)
    assert any("مش من فولدر الاختبار" in p for p in problems)
    assert any("من فولدر الاختبار في train" in p for p in problems)


def test_folder_mode_guessed_dates_do_not_drop_training_photos():
    """التاريخ اللي جه من تاريخ الملف على Drive (غالبًا يوم الرفع) مابيتحسبش في «يوم اختبار»:
    فيديو قديم اترفع في نفس يوم صور الاختبار مايتشالش من التدريب، وصورة اختبار من غير تاريخ ماتشيلش يومها."""
    items = sorted(
        [
            replace(make_item("ours/t1", "ours", 1, note="101", date="20261105"), forced_test=True),
            replace(make_item("ours/t2", "ours", 2, cls="b", note="102", date="20261107"), forced_test=True,
                    date_guessed=True),
            replace(make_item("ours/v1", "ours", 3, note="103", date="20261105"), date_guessed=True),
            make_item("ours/n4", "ours", 4, cls="b", note="104", date="20261107"),
            make_item("ours/n5", "ours", 5, note="105", date="20261105"),  # تاريخ مضمون في يوم اختبار
        ],
        key=lambda it: it.key,
    )
    result = make_split(items, FOLDER_CFG)
    assert verify_split(items, result) == []
    assert result.split["ours/v1"] in (TRAIN, VAL) and result.split["ours/n4"] in (TRAIN, VAL)
    assert result.dropped == {"ours/n5": DROP_TEST_DAY}
    assert any("1 صورة من صورنا اتشالت" in w for w in result.warnings)


# ---------- T10b: الشبه المباشر بس في شيل النسخ وحماية الاختبار (مش بالتسلسل) ----------


def chain_thumbs():
    """3 صور: أ شبه ب (فرق 5)، وب شبه ج (فرق 5)، بس أ مش شبه ج (فرق 10 > 8). يعني أ وج مربوطين بالتسلسل بس."""
    rng = np.random.default_rng(0)
    base = np.asarray(Image.fromarray(rng.integers(0, 256, (6, 6), dtype=np.uint8)).resize((32, 32), Image.BICUBIC),
                      dtype=np.int16)

    def invert(x, col):
        y = x.copy()
        y[:, col:col + 2] = 255 - y[:, col:col + 2]
        return y

    b = invert(base, 0)
    c = invert(b, 8)
    return [np.clip(x, 0, 255).astype(np.uint8) for x in (base, b, c)]


def thumb_item(key, source, thumb, **kw):
    return Item(key=key, source=source, root_label=source, path=None, rel=key, thumb=thumb,
                boxes=[Box("a", "unknown", 0.5, 0.5, 0.5, 0.5)], **kw)


def test_chain_thumbs_are_a_chain():
    from ain_data.dedup import pair_distances
    a, b, c = chain_thumbs()
    variants = np.array([hash_variants(t) for t in (a, b, c)], dtype=np.uint64)
    assert sorted(pair_distances(variants, CFG.hash_max_distance)) == [(0, 1), (1, 2)]


def test_cross_copies_are_direct_not_by_chain():
    """صورنا ~ gp1، وgp1 ~ gp2، وgp2 ~ banha: gp1 بتتشال (نسخة من صورنا)، وbanha بتتشال (نسخة من gp2)،
    بس gp2 بتفضل: هي مش شبه صورنا مباشرةً (قبل T10b التسلسل كان بيشيلها هي كمان)."""
    items = [make_item("banha/b", "banha", 4), make_item("gp/g1", "gp", 2), make_item("gp/g2", "gp", 3),
             make_item("ours/o", "ours", 1, note="1", date="20261101")]
    pairs = [(3, 1), (1, 2), (2, 0)]  # o~g1، g1~g2، g2~b
    drop = cross_source_copies(items, pairs, {"gp": 0, "banha": 1})
    assert {items[i].key for i in drop} == {"gp/g1", "banha/b"}


def test_cross_copies_by_chain_in_a_real_split():
    """بالبصمات الحقيقية: صورنا (أ) ~ banha (ب) ~ gp (ج). banha بتتشال (نسخة من صورنا)، وgp بتفضل: مش شبه
    صورنا مباشرةً، وهي أقوى من banha. قبل T10b التسلسل كان بيشيل gp كمان."""
    a, b, c = chain_thumbs()
    items = sorted([thumb_item("banha/b", "banha", b), thumb_item("gp/c", "gp", c),
                    thumb_item("ours/a", "ours", a, note_id="1", date="20261101")], key=lambda it: it.key)
    result = make_split(items, CFG, {"gp": 0, "banha": 1})
    assert result.dropped == {"banha/b": DROP_CROSS_COPY}
    assert result.split["gp/c"] in (TRAIN, VAL)


def test_test_protection_is_direct_not_the_whole_group():
    """صورة اختبار (أ) في مجموعة كبيرة بالتسلسل: اللي شبهها مباشرةً (ب) بيتشال، واللي في السلسلة بس (ج) بيفضل
    في التدريب. قبل T10b المجموعة كلها كانت بتتشال (في أول تشغيل: حوالي 62 ألف صورة)."""
    a, b, c = chain_thumbs()
    items = sorted([
        thumb_item("ours/a", "ours", a, note_id="1", date="20261105", forced_test=True),
        thumb_item("ours/b", "ours", b, note_id="2", date="20261031"),
        thumb_item("ours/c", "ours", c, note_id="3", date="20261031"),
        thumb_item("ours/a2", "ours", c, note_id="1", date="20261031"),  # نفس رقم الورقة بتاعة الاختبار
    ], key=lambda it: it.key)
    result = make_split(items, FOLDER_CFG)
    assert verify_split(items, result) == []
    assert result.split["ours/a"] == TEST
    assert result.dropped == {"ours/b": DROP_LEAK, "ours/a2": DROP_LEAK}
    assert result.split["ours/c"] in (TRAIN, VAL)


def test_direct_neighbours_by_origin_and_note():
    items = [
        replace(make_item("ours/t_jpg.rf.1", "ours", 1, note="7", date="20261105"), origin="ours:t", forced_test=True),
        replace(make_item("ours/t_jpg.rf.2", "ours", 2, note="8", date="20261031"), origin="ours:t"),
        make_item("ours/same_note", "ours", 3, note="7", date="20261031"),
        make_item("roboflow/note7", "roboflow", 4, note="7"),  # رقم الورقة بيتحسب لصورنا بس
        make_item("ours/far", "ours", 5, note="9", date="20261031"),
    ]
    assert direct_neighbours(items, [], {0}) == {1, 2}


def test_threshold_sweep_counts_groups_and_copies():
    items = [make_item("gp/g1", "gp", 1), make_item("gp/g2", "gp", 2), make_item("banha/b", "banha", 3),
             make_item("ours/o", "ours", 4, note="1", date="20261101")]
    image_d = {(0, 1): 2, (1, 2): 6, (2, 3): 8}  # g1~g2 قريبين، g2~b أبعد، b~o أبعد
    note_d = {(0, 3): 3}
    rows = threshold_sweep(items, image_d, note_d, {"gp": 0, "banha": 1}, [2, 8], [2, 3])
    by = {(r["image"], r["note"]): r for r in rows}
    assert (by[(2, 2)]["biggest"], by[(2, 2)]["copies"]) == (2, 0)  # g1+g2 بس، ومصدر واحد
    assert by[(2, 3)]["biggest"] == 3  # g1+g2+o ببصمة الورقة
    # g2~b وb~o: b بس بتتشال (مرة واحدة)، والنسخة اللي اتشالت مابتربطش g2 بـ o
    assert (by[(8, 2)]["biggest"], by[(8, 2)]["copies"]) == (2, 1)
    assert by[(8, 3)]["biggest"] == 3 and by[(8, 3)]["biggest_pct"] == 75.0


def test_report_has_the_sweep_and_val_per_source(sources):
    items = fixture_items(sources)
    cfg = replace(CFG, sweep_image=(4, 8), sweep_note=(3, 6), target_val_boxes=1000)
    result = make_split(items, cfg)
    assert len(result.sweep) == 4
    report = build_report(items, result, load_classes(FIXTURE_CLASSES), cfg, [], [], None, None)
    assert "## تجربة حدود الشبه (T10b)" in report and "← الحالي" in report
    assert "## المراجعة لكل فئة ومصدر" in report and "⚠ مراجعة أقل من 1000" in report


def test_a_dropped_copy_does_not_join_two_kept_images():
    """جاهزة (gp) ~ نسخة (banha، بتتشال لأنها شبه gp) ~ جاهزة تانية (kaggle، أضعف من banha ومش شبه gp):
    kaggle بتتشال كمان (شبه banha مباشرةً). بس صورتين باقيين مربوطين بنسخة اتشالت بس بيبقوا مجموعتين."""
    a, b, c = chain_thumbs()
    items = sorted([thumb_item("gp/a", "gp", a), thumb_item("banha/b", "banha", b),
                    thumb_item("gp/c", "gp", c)], key=lambda it: it.key)
    result = make_split(items, CFG, {"gp": 0, "banha": 1})
    assert result.dropped == {"banha/b": DROP_CROSS_COPY}
    assert result.group["gp/a"] != result.group["gp/c"]  # من غير banha مش شبه بعض


def test_random_test_mode_does_not_use_the_big_group():
    """الوضع العشوائي (T05/T10a): صورنا اللي في نفس المجموعة الكبيرة بس بأرقام ورق وأيام مختلفة ومش شبه بعض
    مباشرةً بيفضلوا بلوكات منفصلة، فينفع يبقى فيه اختبار وتدريب."""
    a, b, c = chain_thumbs()
    items = sorted([thumb_item("gp/b", "gp", b),  # الكوبري بين صورتين مننا
                    thumb_item("ours/a", "ours", a, note_id="1", date="20261101"),
                    thumb_item("ours/c", "ours", c, note_id="2", date="20261102")], key=lambda it: it.key)
    result = make_split(items, replace(CFG, ours_test_fraction=0.5), {"gp": 0})
    assert verify_split(items, result) == []
    assert TEST in {result.split.get("ours/a"), result.split.get("ours/c")}
    assert not any("كل صورنا مجموعة واحدة" in w for w in result.warnings)


def test_a_test_copy_still_protects_its_neighbours():
    """صورتين في فولدر الاختبار شبه بعض (ت1 وت2): ت2 بتتشال كنسخة، والصورة اللي شبه ت2 (ومش شبه ت1) بتتشال برضه."""
    a, b, c = chain_thumbs()
    items = sorted([
        thumb_item("ours/t1", "ours", a, note_id="1", date="20261105", forced_test=True),
        thumb_item("ours/t2", "ours", b, note_id="2", date="20261105", forced_test=True),
        thumb_item("ours/y", "ours", c, note_id="3", date="20261031"),  # من صورنا في يوم تاني، شبه ت2 بس
    ], key=lambda it: it.key)
    result = make_split(items, FOLDER_CFG)
    assert verify_split(items, result) == []
    assert result.split["ours/t1"] == TEST
    assert result.dropped["ours/t2"] == DROP_TEST_COPY
    assert result.dropped["ours/y"] == DROP_LEAK
