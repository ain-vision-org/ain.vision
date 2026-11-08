"""التقسيم تدريب / مراجعة / اختبار من غير ما نفس الورقة (أو صور شبه بعض) تبقى في قسمين.

1. مجموعات عامة (G): صورتين في مجموعة واحدة لو ليهم نفس الأصل في Roboflow، أو شبه بعض
   بالبصمة، أو فيهم ورقة شبه بعض بالبصمة من جوه المربع (T10: نفس الورقة على خلفية تانية)،
   أو نفس رقم الورقة في صورنا. المجموعة كلها بتروح قسم واحد (تدريب أو مراجعة).
   T10: الصورة اللي موجودة (أو شبهها خالص) في أكتر من مصدر بتفضل منها نسخة المصدر الأقوى بس (DROP_CROSS_COPY):
   صورنا، وبعدين المصادر القوية بالترتيب، وبعدين الإضافية.
   T10b: شيل النسخ وحماية الاختبار بالشبه **المباشر** بس (مش بالمجموعة): التسلسل (أ شبه ب، وب شبه ج)
   في الداتا الجاهزة لمّ تقريبًا كل الصور في مجموعة واحدة، وكان بيشيلها كلها (التحليل 13.3).
2. الاختبار من صورنا بس: بنجمّع صورنا اللي ليها نفس الورقة أو نفس اليوم (D)، ونختار مجموعات كاملة للاختبار.
   كده ورق الاختبار تلقائيًا ورق تاني ومتصوّر في أيام تانية (قاعدة 13.3).
   T10b (test_from_folder): الاختبار = صور فولدر الاختبار على Drive بس (forced_test)، وصورنا التانية
   المتصوّرة في نفس يوم صورة اختبار بتتشال (DROP_TEST_DAY) بدل ما التقسيم يقف.
3. حماية الاختبار: أي صورة شبه صورة اختبار مباشرةً (بالبصمة، أو نفس الأصل، أو نفس الورقة) بتتشال.
4. الباقي بيتقسم تدريب ومراجعة بمجموعات G (من غير صور الاختبار واللي اتشالت).
5. verify_split بيتأكد من كل ده في الآخر.
"""

from __future__ import annotations

import random
from collections import Counter
from dataclasses import dataclass, field

import numpy as np

from .config import OURS, DataConfig
from .convert import Item
from .dedup import UnionFind, hash_variants, pair_distances

TRAIN, VAL, TEST = "train", "val", "test"
SPLITS = (TRAIN, VAL, TEST)

DROP_LEAK = "leak"
DROP_UNNAMED = "unnamed"
DROP_TEST_COPY = "test_copy"
DROP_CROSS_COPY = "cross_copy"
DROP_TEST_DAY = "test_day"
DROP_LABELS = {
    DROP_CROSS_COPY: "نفس الصورة (أو شبهها خالص) في مصدر أقوى (اتشالت؛ نسخة المصدر الأقوى فضلت)",
    DROP_LEAK: "شبه صورة اختبار أو من نفس الورقة (اتشالت عشان الاختبار يفضل نضيف)",
    DROP_UNNAMED: "من صورنا ومن غير رقم ورقة وتاريخ في الاسم، وفيه اختبار (اتشالت: ممكن تبقى نفس ورقة في الاختبار)",
    DROP_TEST_COPY: "نسخة تانية (نفس الأصل في Roboflow أو شبهها خالص) من صورة في الاختبار (اتشالت؛ الاختبار فيه نسخة واحدة)",
    DROP_TEST_DAY: "من صورنا ومتصوّرة في نفس يوم صورة اختبار (اتشالت: صور الاختبار لازم من يوم تاني)",
}


@dataclass
class SplitResult:
    split: dict[str, str] = field(default_factory=dict)  # key -> train/val/test
    dropped: dict[str, str] = field(default_factory=dict)  # key -> السبب
    group: dict[str, int] = field(default_factory=dict)  # key -> رقم المجموعة G
    pairs: list[tuple[int, int]] = field(default_factory=list)  # أزواج الصور الشبه بعض (أرقام في items)
    note_pairs: int = 0  # منهم كام زوج اتمسك ببصمة الورقة بس (مش الصورة كلها)
    warnings: list[str] = field(default_factory=list)
    test_from_folder: bool = False  # T10b: الاختبار من فولدر الاختبار بس
    sweep: list[dict] = field(default_factory=list)  # T10b: جدول تجربة حدود الشبه (threshold_sweep)


def _main_class(items: list[Item]) -> str:
    counts = Counter(b.class_id for it in items for b in it.boxes)
    return min(counts, key=lambda c: (-counts[c], c)) if counts else ""


def _test_eligible(item: Item) -> bool:
    return item.source == "ours" and item.note_id is not None and item.date is not None


def global_groups(items: list[Item], pairs: list[tuple[int, int]]) -> UnionFind:
    uf = UnionFind(len(items))
    first: dict[tuple[str, str], int] = {}
    for i, it in enumerate(items):
        keys = []
        if it.origin:
            keys.append(("origin", it.origin))
        if it.source == "ours" and it.note_id is not None:
            keys.append(("note", it.note_id))
        for k in keys:
            if k in first:
                uf.union(first[k], i)
            else:
                first[k] = i
    for i, j in pairs:
        uf.union(i, j)
    return uf


def note_pair_distances(items: list[Item], max_distance: int) -> dict[tuple[int, int], int]:
    """أزواج الصور (i < j) اللي فيهم ورقة شبه بعض من جوه المربع، حتى لو الخلفية مختلفة -> أقل فرق."""
    owner = [i for i, it in enumerate(items) for _ in it.note_thumbs]
    if len(owner) < 2:
        return {}
    variants = np.array([hash_variants(t) for it in items for t in it.note_thumbs], dtype=np.uint64)
    out: dict[tuple[int, int], int] = {}
    for (a, b), d in pair_distances(variants, max_distance).items():
        i, j = owner[a], owner[b]
        if i != j:
            key = (min(i, j), max(i, j))
            out[key] = min(d, out.get(key, d))
    return out


def note_pairs(items: list[Item], max_distance: int) -> list[tuple[int, int]]:
    """أزواج الصور (i < j) اللي فيهم ورقة شبه بعض من جوه المربع، حتى لو الخلفية مختلفة."""
    return sorted(note_pair_distances(items, max_distance))


def _class_group_warnings(items: list[Item], groups: list[list[int]], cfg: DataConfig) -> list[str]:
    """لو مجموعة واحدة واخدة أكتر من نص صور فئة: غالبًا حد بصمة الورقة واسع، والمراجعة هتبقى ناقصة الفئة دي."""
    warnings = []
    total = Counter(c for it in items for c in it.class_ids)
    for c in sorted(total):
        biggest = max(sum(1 for i in g if c in items[i].class_ids) for g in groups)
        if biggest >= cfg.warn_group_min_images and biggest > 0.5 * total[c]:
            warnings.append(
                f"الفئة {c}: {biggest} صورة من {total[c]} في مجموعة واحدة (ورق شبه بعض)، فممكن المراجعة تبقى فاضية منها. "
                "لو ده كتير، صغّر note_hash_max_distance في data_config.yaml"
            )
    return warnings


def _strength(source: str, rank: dict[str, int]) -> tuple:
    """أصغر = أقوى: صورنا دايمًا الأقوى، وبعدين ترتيب rank، وبعدين بالاسم."""
    return (-1 if source == OURS else rank.get(source, len(rank)), source)


def cross_source_copies(items: list[Item], image_pairs: list[tuple[int, int]], rank: dict[str, int]) -> set[int]:
    """الصور اللي ليها نسخة **مباشرة** في مصدر أقوى (rank أصغر = أقوى، وصورنا دايمًا الأقوى). بيرجّع أرقامها في items.
    نسخة = هي نفسها شبه صورة في المصدر الأقوى بالبصمة (الصورة كلها)، أو ليهم نفس الأصل في Roboflow بنفس الاسم.
    T10b: مش بالتسلسل (أ شبه ب، وب شبه ج): التسلسل كان بيشيل الداتا الجاهزة كلها تقريبًا."""
    drop = set()
    for i, j in image_pairs:
        si, sj = items[i].source, items[j].source
        if si != sj:
            weaker = i if _strength(si, rank) > _strength(sj, rank) else j
            drop.add(weaker)
    by_origin: dict[str, list[int]] = {}  # نفس الصورة الأصلية (X_jpg.rf.*) حتى لو الـ augmentation بعّد البصمة
    for i, it in enumerate(items):
        if it.origin:
            by_origin.setdefault(it.origin.split(":", 1)[1], []).append(i)
    for members in by_origin.values():
        if len({items[i].source for i in members}) > 1:
            best = min(_strength(items[i].source, rank) for i in members)
            drop.update(i for i in members if _strength(items[i].source, rank) > best)
    return drop


def threshold_sweep(items: list[Item], image_d: dict[tuple[int, int], int], note_d: dict[tuple[int, int], int],
                    rank: dict[str, int], image_steps: list[int], note_steps: list[int]) -> list[dict]:
    """T10b: لكل حد للصورة كلها × حد للورقة: أكبر مجموعة (بالتسلسل) قد إيه، وكام صورة هتتشال كنسخة (مباشر).
    عشان الحد في data_config.yaml يتختار بأرقام الداتا الحقيقية من تشغيل واحد."""
    n = len(items)
    rows = []
    for di in image_steps:
        img = [p for p, d in image_d.items() if d <= di]
        copies = cross_source_copies(items, img, rank)
        for dn in note_steps:
            pairs = img + [p for p, d in note_d.items() if d <= dn]
            uf = global_groups(items, [(i, j) for i, j in pairs if i not in copies and j not in copies])
            sizes = [len(g) for g in uf.groups()]
            biggest = max(sizes, default=0)
            rows.append({"image": di, "note": dn, "groups": len(sizes), "biggest": biggest,
                         "biggest_pct": round(100 * biggest / n, 1) if n else 0.0, "copies": len(copies)})
    return rows


def direct_neighbours(items: list[Item], pairs: list[tuple[int, int]], test: set[int]) -> set[int]:
    """الصور اللي برّه الاختبار وشبه صورة اختبار **مباشرةً**: بالبصمة (الصورة أو الورقة)، أو نفس الأصل في
    Roboflow، أو نفس رقم الورقة في صورنا."""
    out = set()
    for i, j in pairs:
        if (i in test) != (j in test):
            out.add(j if i in test else i)
    test_origins = {items[i].origin for i in test if items[i].origin}
    test_notes = {items[i].note_id for i in test if items[i].source == OURS and items[i].note_id is not None}
    for i, it in enumerate(items):
        if i in test:
            continue
        if (it.origin and it.origin in test_origins) or (it.source == OURS and it.note_id in test_notes):
            out.add(i)
    return out


def make_split(items: list[Item], cfg: DataConfig, rank: dict[str, int] | None = None) -> SplitResult:
    """rank (T10): ترتيب قوة المصادر (0 = الأقوى). من غيره: صورنا الأول وبعدين بالاسم."""
    order = sorted(range(len(items)), key=lambda i: items[i].key)
    if order != list(range(len(items))):
        raise ValueError("items لازم تكون مترتبة بالـ key")
    rng = random.Random(cfg.seed)
    result = SplitResult(test_from_folder=cfg.test_from_folder)

    variants = np.array([hash_variants(it.thumb) for it in items], dtype=np.uint64).reshape(-1, 8)
    # البصمات بتتقارن مرة واحدة لحد أكبر حد في جدول التجربة، وبعدين بنفلتر لحد الإعدادات
    image_d = pair_distances(variants, max([cfg.hash_max_distance, *cfg.sweep_image]))
    note_d = note_pair_distances(items, max([cfg.note_hash_max_distance, *cfg.sweep_note]))
    if cfg.sweep_image and cfg.sweep_note:
        result.sweep = threshold_sweep(items, image_d, note_d, rank or {}, cfg.sweep_image, cfg.sweep_note)
    image_pairs = sorted(p for p, d in image_d.items() if d <= cfg.hash_max_distance)
    copies = cross_source_copies(items, image_pairs, rank or {})
    for i in sorted(copies):
        result.dropped[items[i].key] = DROP_CROSS_COPY
    by_note = sorted(p for p, d in note_d.items() if d <= cfg.note_hash_max_distance)
    result.pairs = sorted(set(image_pairs) | set(by_note))
    result.note_pairs = len(set(by_note) - set(image_pairs))
    # النسخ اللي اتشالت مابتربطش صور باقية ببعض (T10b: كانت كباري بين المصادر)
    uf = global_groups(items, [(i, j) for i, j in result.pairs if i not in copies and j not in copies])
    groups = uf.groups()
    for gid, members in enumerate(groups):
        for i in members:
            result.group[items[i].key] = gid

    biggest = max((len(g) for g in groups), default=0)
    if biggest >= cfg.warn_group_min_images and biggest > cfg.warn_group_fraction * len(items):
        result.warnings.append(
            f"أكبر مجموعة صور شبه بعض فيها {biggest} صورة من {len(items)}: "
            "ممكن حد التشابه (hash_max_distance أو note_hash_max_distance) واسع زيادة"
        )
    result.warnings += _class_group_warnings(items, groups, cfg)

    # 2. اختيار الاختبار من صورنا
    test: set[int] = set()
    eligible = [i for i, it in enumerate(items) if _test_eligible(it)]
    if cfg.test_from_folder:
        test = {i for i in eligible if items[i].forced_test and items[i].key not in result.dropped}
        if not test:
            result.warnings.append("مفيش صور اختبار (فولدر «test - اختبار» على Drive فاضي أو مش موجود)، فمفيش اختبار.")
    elif eligible and cfg.ours_test_fraction > 0:
        d = UnionFind(len(items))
        first: dict[tuple[str, str], int] = {}
        for i in eligible:
            for k in (("note", items[i].note_id), ("date", items[i].date)):
                if k in first:
                    d.union(first[k], i)
                else:
                    first[k] = i
        eligible_set = set(eligible)
        for i, j in result.pairs:
            if i in eligible_set and j in eligible_set:
                d.union(i, j)
        first_origin_d: dict[str, int] = {}  # نفس الأصل في Roboflow بس (مش المجموعة كلها: T10b)
        for i in eligible:
            o = items[i].origin
            if o:
                if o in first_origin_d:
                    d.union(first_origin_d[o], i)
                else:
                    first_origin_d[o] = i
        blocks = d.groups(eligible)
        if len(blocks) < 2:
            result.warnings.append(
                "كل صورنا مجموعة واحدة (نفس الورقة أو نفس اليوم)، فمفيش اختبار. "
                "صوّر ورق الاختبار في يوم لوحده وبأرقام ورق تانية."
            )
        else:
            rng.shuffle(blocks)
            total = Counter(c for it in items for c in it.class_ids)
            in_test: Counter = Counter()
            target = cfg.ours_test_fraction * len(eligible)

            def can_add(block: list[int]) -> bool:
                block_counts = Counter(c for i in block for c in items[i].class_ids)
                # كل فئة لازم يفضل ليها صورة واحدة على الأقل برّه الاختبار
                return all(total[c] - in_test[c] - n >= 1 for c, n in block_counts.items())

            def add(block: list[int]) -> None:
                test.update(block)
                in_test.update(c for i in block for c in items[i].class_ids)

            chosen: set[int] = set()
            for c in sorted({c for i in eligible for c in items[i].class_ids}):  # الأول: كل فئة ليها اختبار
                if in_test[c]:
                    continue
                for bi, block in enumerate(blocks):
                    if bi not in chosen and any(c in items[i].class_ids for i in block) and can_add(block):
                        add(block)
                        chosen.add(bi)
                        break
            for bi, block in enumerate(blocks):  # بعدين: نكمّل لحد النسبة
                if len(test) >= target:
                    break
                if bi not in chosen and len(test) + len(block) <= target + len(block) / 2 and can_add(block):
                    add(block)
                    chosen.add(bi)
            if len(chosen) == len(blocks):
                result.warnings.append("كل مجموعات صورنا راحت الاختبار؛ مفيش صور لينا في التدريب")

    # نسخة واحدة بس من كل صورة في الاختبار (Roboflow ممكن يكون عامل augmentation)
    test_copies: set[int] = set()
    if test:
        same = UnionFind(len(items))
        first_origin: dict[str, int] = {}
        for i in sorted(test):
            o = items[i].origin
            if o:
                if o in first_origin:
                    same.union(first_origin[o], i)
                else:
                    first_origin[o] = i
        for i, j in result.pairs:
            if i in test and j in test:
                same.union(i, j)
        for members in same.groups(sorted(test)):
            for i in members[1:]:
                result.dropped[items[i].key] = DROP_TEST_COPY
                test.discard(i)
                test_copies.add(i)

    for i in sorted(test):
        result.split[items[i].key] = TEST

    # 3. حماية الاختبار: بالشبه المباشر بس (T10b)، مش بالمجموعة كلها
    # والنسخ اللي اتشالت من الاختبار كمان: اللي شبهها شبه صورة اختبار تقريبًا
    for i in sorted(direct_neighbours(items, result.pairs, test | test_copies)):
        if items[i].key not in result.dropped:
            result.dropped[items[i].key] = DROP_LEAK
    if test:
        for it in items:
            if it.source == "ours" and not _test_eligible(it) and it.key not in result.dropped:
                result.dropped[it.key] = DROP_UNNAMED
    if test and cfg.test_from_folder:
        # التاريخ اللي جه من تاريخ الملف على Drive (date_guessed) غالبًا يوم الرفع مش التصوير: مابيتحسبش
        test_days = {items[i].date for i in test if not items[i].date_guessed}
        for i, it in enumerate(items):
            if (i not in test and it.source == "ours" and not it.date_guessed and it.date in test_days
                    and it.key not in result.dropped):
                result.dropped[it.key] = DROP_TEST_DAY
        same_day = sum(1 for r in result.dropped.values() if r == DROP_TEST_DAY)
        if same_day:
            result.warnings.append(
                f"{same_day} صورة من صورنا اتشالت من التدريب عشان متصوّرة في نفس يوم صورة اختبار "
                f"({', '.join(sorted(test_days))}). صور الاختبار لازم تبقى من يوم تاني."
            )

    # 4. تدريب ومراجعة
    remaining = [[i for i in g if i not in test and items[i].key not in result.dropped] for g in groups]
    remaining = [g for g in remaining if g]
    total_by_class = Counter(_main_class([items[i]]) for g in remaining for i in g)
    in_val: Counter = Counter()
    rng.shuffle(remaining)
    remaining.sort(key=len, reverse=True)  # sort ثابت: المتساويين بيفضلوا بترتيب الـ shuffle
    for members in remaining:
        main = _main_class([items[i] for i in members])
        target = cfg.val_fraction * total_by_class[main]
        split = VAL if in_val[main] + len(members) / 2 <= target else TRAIN
        if split == VAL:
            in_val[main] += len(members)
        for i in members:
            result.split[items[i].key] = split
    return result


def verify_split(items: list[Item], result: SplitResult) -> list[str]:
    """كل المشاكل في التقسيم. فاضية = تمام."""
    problems = []
    where = {it.key: result.split.get(it.key) for it in items if it.key not in result.dropped}
    for it in items:
        if it.key not in result.dropped and where[it.key] not in SPLITS:
            problems.append(f"صورة مالهاش قسم: {it.key}")

    def check_shared(label: str, key_of) -> None:
        seen: dict[str, set[str]] = {}
        for it in items:
            k = key_of(it)
            if k is not None and where.get(it.key):
                seen.setdefault(k, set()).add(where[it.key])
        for k, splits in sorted(seen.items()):
            if len(splits) > 1:
                problems.append(f"{label} {k} في أكتر من قسم: {', '.join(sorted(splits))}")

    check_shared("الورقة", lambda it: it.note_id if it.source == "ours" else None)
    check_shared("أصل Roboflow", lambda it: it.origin)

    for i, j in result.pairs:
        a, b = where.get(items[i].key), where.get(items[j].key)
        if a and b and a != b:
            problems.append(f"صورتين شبه بعض في قسمين: {items[i].key} ({a}) و{items[j].key} ({b})")

    for it in items:
        if where.get(it.key) == TEST and (it.source != OURS or not _test_eligible(it)):
            problems.append(f"صورة في الاختبار مش من صورنا (أو من غير رقم ورقة وتاريخ): {it.key}")

    has_test = any(where.get(it.key) == TEST for it in items)
    if result.test_from_folder:
        for it in items:
            if where.get(it.key) == TEST and not it.forced_test:
                problems.append(f"صورة في الاختبار مش من فولدر الاختبار: {it.key}")
            if it.forced_test and where.get(it.key) in (TRAIN, VAL):
                problems.append(f"صورة من فولدر الاختبار في {where[it.key]}: {it.key}")
    for it in items:
        if has_test and it.source == "ours" and where.get(it.key) and not _test_eligible(it):
            problems.append(f"صورة من صورنا من غير رقم ورقة وتاريخ وفيه اختبار: {it.key}")

    test_origins = Counter(it.origin for it in items if where.get(it.key) == TEST and it.origin)
    for origin, n in sorted(test_origins.items()):
        if n > 1:
            problems.append(f"أصل Roboflow {origin} في الاختبار {n} مرات")
    for i, j in result.pairs:
        if where.get(items[i].key) == TEST == where.get(items[j].key):
            problems.append(f"صورتين شبه بعض في الاختبار: {items[i].key} و{items[j].key}")

    test_days = {it.date for it in items if where.get(it.key) == TEST and not it.date_guessed}
    for it in items:
        if it.source == "ours" and where.get(it.key) in (TRAIN, VAL) and not it.date_guessed and it.date in test_days:
            problems.append(f"صورة {it.key} متصوّرة في يوم اختبار ({it.date}) وهي في {where[it.key]}")
    return problems
