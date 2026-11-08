"""تقرير العدد (markdown): لكل فئة، ولكل فئة × ظرف، والمشاكل، والأسامي."""

from __future__ import annotations

from collections import Counter

from .config import OURS, SIDES, ClassTable, DataConfig
from .convert import PROBLEM_LABELS, Item, Problem
from .guess import guess
from .split import DROP_LABELS, SPLITS, TEST, TRAIN, VAL, SplitResult

SPLIT_AR = {TRAIN: "تدريب", VAL: "مراجعة", TEST: "اختبار"}
LEVEL_AR = {"strong": "قوي", "extra": "إضافي", OURS: "صورنا"}


def source_ar(source: str) -> str:
    return "صورنا" if source == OURS else source
SIDE_AR = {"front": "وش", "back": "ضهر", "unknown": "مش معروف"}
EXAMPLES = 5


def _table(header: list[str], rows: list[list]) -> list[str]:
    lines = ["| " + " | ".join(header) + " |", "|" + "---|" * len(header)]
    lines += ["| " + " | ".join(str(c) for c in row) + " |" for row in rows]
    return lines


def mapping_status(mapping, guessed: str | None = None) -> tuple[str, str, str]:
    """(بيتربط بـ، الوش، الحالة). guessed: تخمين لاسم مش في الجدول (T10)."""
    if mapping is None:
        return (f"تخمين: {guessed}؟" if guessed else "—"), "—", "✗ مش في الجدول"
    target = "(بيتشال: ignore)" if mapping.ignored else mapping.class_id
    status = "✓ متأكد" if mapping.confirmed else "⚠ لسه مش متأكد"
    if mapping.note:
        status += f" ({mapping.note})"
    return target, SIDE_AR[mapping.side] if not mapping.ignored else "—", status


def names_table(rows: list[dict]) -> list[str]:
    body = []
    for r in rows:
        target, side, status = mapping_status(r["mapping"], guess(r["name"]) if r["mapping"] is None else None)
        body.append([source_ar(r["source"]), f"`{r['name']}`", r["count"], target, side, status])
    return _table(["المصدر", "الاسم الأصلي", "عدد المربعات", "بيتربط بـ", "الوش", "الحالة"], body)


def sources_table(sources: list[dict]) -> list[str]:
    """T10: كل مصدر دخل ولا لأ، وليه، وكام صورة."""
    body = []
    for s in sources:
        kept = "—" if s.get("kept") is None else s["kept"]
        body.append([
            source_ar(s["source"]) + (f" ({s['label']})" if s["label"] != s["source"] else ""), LEVEL_AR[s["level"]],
            "✓ دخل" if s["used"] else "✗ لأ", s["reason"] or "—", s["images"], kept, "—" if s.get("cross") is None else s["cross"],
        ])
    return _table(["المصدر", "المستوى", "دخل؟", "السبب", "صور اتقرت", "صور دخلت", "اتشالت (نسخة في مصدر أقوى)"], body)


def build_report(
    items: list[Item],
    result: SplitResult,
    table: ClassTable,
    cfg: DataConfig,
    problems: list[Problem],
    name_rows: list[dict],
    repeats: dict[str, int] | None = None,
    sources: list[dict] | None = None,
) -> str:
    kept = [it for it in items if it.key not in result.dropped]
    split_of = result.split
    boxes = Counter()  # (class, split)
    by_source = Counter()  # (class, source)
    by_side = Counter()  # (class, side)
    for it in kept:
        for b in it.boxes:
            boxes[(b.class_id, split_of[it.key])] += 1
            by_source[(b.class_id, it.source)] += 1
            by_side[(b.class_id, b.side)] += 1

    used_sources = sorted({it.source for it in items}, key=lambda s: (s == OURS, s))
    if sources:
        used_sources = list(dict.fromkeys(s["source"] for s in sources if s["used"]))
    out = ["# تقرير الداتا (T05، T10)", ""]
    if sources:
        out += ["## المصادر", "", *sources_table(sources), ""]
    out.append("الأرقام في الجداول = عدد **المربعات** (الورقة الواحدة في الصورة = مربع).")
    out.append("")
    out.append("## لكل فئة")
    out.append("")
    rows = []
    for c in table.classes:
        tr, va, te = (boxes[(c.id, s)] for s in SPLITS)
        notes = []
        if tr < cfg.target_train_boxes:
            notes.append(f"⚠ تدريب أقل من {cfg.target_train_boxes}")
        if cfg.target_val_boxes and va < cfg.target_val_boxes:
            notes.append(f"⚠ مراجعة أقل من {cfg.target_val_boxes}")
        if te == 0:
            notes.append("⚠ مفيش صور اختبار")
        elif te < cfg.target_test_boxes:
            notes.append(f"⚠ اختبار أقل من {cfg.target_test_boxes}")
        rows.append(
            [f"{c.ar} (`{c.id}`)", tr, va, te]
            + [by_source[(c.id, s)] for s in used_sources]
            + [by_side[(c.id, s)] for s in SIDES]
            + ["، ".join(notes) or "✓"]
        )
    header = ["الفئة", "تدريب", "مراجعة", "اختبار"] + [source_ar(s) for s in used_sources]
    header += [SIDE_AR[s] for s in SIDES] + ["ملاحظة"]
    out += _table(header, rows)
    out.append("")

    out.append("## عدد الصور")
    out.append("")
    img_rows = []
    for s in SPLITS:
        in_split = [it for it in kept if split_of[it.key] == s]
        img_rows.append(
            [SPLIT_AR[s], len(in_split)]
            + [sum(1 for it in in_split if it.source == src) for src in used_sources]
            + [sum(1 for it in in_split if not it.boxes)]
        )
    out += _table(["القسم", "صور", *(source_ar(s) for s in used_sources), "من غير مربعات"], img_rows)
    out.append("")
    out.append(
        f"- مجموعات الصور (ورقة واحدة أو صور شبه بعض): {len(set(result.group.values()))}، "
        f"وأكبر مجموعة: {max(Counter(result.group.values()).values(), default=0)} صورة."
    )
    out.append(
        f"- أزواج صور شبه بعض اتلقت: {len(result.pairs)}، "
        f"منهم {result.note_pairs} اتمسكوا ببصمة الورقة من جوه المربع بس (نفس الورقة على خلفية تانية)."
    )
    out.append("")
    out.append("## المراجعة لكل فئة ومصدر (عدد المربعات)")
    out.append("")
    out.append("المراجعة بتتاخد من صور مش شبه أي صورة في التدريب، فممكن تبقى قليلة من مصدر أو فئة.")
    out.append("")
    val_rows = [[f"{c.ar} (`{c.id}`)"] + [sum(1 for it in kept if split_of[it.key] == VAL and it.source == src
                                              for b in it.boxes if b.class_id == c.id) for src in used_sources]
                for c in table.classes]
    out += _table(["الفئة", *(source_ar(s) for s in used_sources)], val_rows)
    out.append("")
    if result.sweep:
        out.append("## تجربة حدود الشبه (T10b)")
        out.append("")
        out.append(
            f"الحد الحالي: الصورة كلها {cfg.hash_max_distance}، والورقة {cfg.note_hash_max_distance} (`dedup:` في "
            "`data_config.yaml`). أكبر مجموعة بتروح قسم واحد (تدريب أو مراجعة)، فلو كبيرة أوي المراجعة بتبقى من "
            "الصور «الغريبة» بس. «نسخ هتتشال» = صور جاهزة شبه صورة في مصدر أقوى مباشرةً."
        )
        out.append("")
        sweep_rows = [[r["image"], r["note"], r["groups"], f"{r['biggest']} ({r['biggest_pct']}%)", r["copies"]]
                      + ["← الحالي" if (r["image"], r["note"]) == (cfg.hash_max_distance, cfg.note_hash_max_distance) else ""]
                      for r in result.sweep]
        out += _table(["حد الصورة", "حد الورقة", "مجموعات", "أكبر مجموعة", "نسخ هتتشال", ""], sweep_rows)
        out.append("")
    test_notes = sorted({it.note_id for it in kept if split_of[it.key] == TEST}, key=int)
    test_days = sorted({it.date for it in kept if split_of[it.key] == TEST})
    out.append(f"- ورق الاختبار: {', '.join('N' + n for n in test_notes) or '—'}؛ أيام الاختبار: {', '.join(test_days) or '—'}.")
    out.append("")

    repeated = {c: r for c, r in (repeats or {}).items() if r > 1}
    if repeated:
        out.append("## فئات صورها بتتكرر في التدريب (وزن أكبر)")
        out.append("")
        out.append(
            f"فئة مربعاتها في التدريب أقل من {cfg.oversample_below} × الوسيط بتاع الفئات، صورها بتتكرر في التدريب بس "
            f"(لحد {cfg.oversample_max_repeat} مرات). المراجعة مابتتكررش."
        )
        out.append("")
        body = [[f"{table.info(c).ar} (`{c}`)", boxes[(c, TRAIN)], r] for c, r in sorted(repeated.items())]
        out += _table(["الفئة", "مربعات التدريب", "بتتكرر كام مرة"], body)
        out.append("")

    ours = [it for it in kept if it.source == "ours"]
    out.append("## لكل فئة × ظرف (صورنا بس)")
    out.append("")
    if not ours:
        out.append("مفيش صور لينا لسه (بتيجي في T10). الداتا الجاهزة ظروفها مش معروفة.")
        out.append("")
    else:
        out.append("الأرقام هنا = عدد **الصور** اللي فيها الفئة دي بالظرف ده (كل الأقسام).")
        out.append("")
        ours_classes = [c for c in table.classes if any(c.id in it.class_ids for it in ours)]
        without = [c.ar for c in table.classes if c not in ours_classes]
        if without:
            out.append(f"⚠ فئات مالهاش ولا صورة من صورنا: {'، '.join(without)}")
            out.append("")
        for kind, kind_ar in cfg.condition_kinds.items():
            words = [w for w, (k, _) in cfg.condition_words.items() if k == kind]
            if kind == "phone":
                words = sorted({w for it in ours for k, w in it.conditions if k == "phone"})
            counts = Counter((c, w) for it in ours for c in it.class_ids for k, w in set(it.conditions) if k == kind)
            missing = sum(1 for it in ours if not any(k == kind for k, _ in it.conditions))
            labels = [cfg.condition_words[w][1] if w in cfg.condition_words else w for w in words]
            out.append(f"### {kind_ar}")
            out.append("")
            body = []
            for c in ours_classes:
                row = [counts[(c.id, w)] for w in words]
                body.append([c.ar, *row, "⚠ ناقص" if any(v == 0 for v in row) else "✓"])
            out += _table(["الفئة", *labels, "ملاحظة"], body)
            if missing:
                out.append("")
                out.append(f"صور مفيهاش {kind_ar} في الاسم: {missing}")
            out.append("")

    out.append("## صور ومربعات اتشالت أو اتعدّلت")
    out.append("")
    drop_counts = Counter(result.dropped.values())
    if not problems and not drop_counts:
        out.append("مفيش.")
    for reason, n in sorted(drop_counts.items()):
        out.append(f"- {DROP_LABELS[reason]}: {n}")
        for key in sorted(k for k, r in result.dropped.items() if r == reason)[:EXAMPLES]:
            out.append(f"  - `{key}`")
    by_kind: dict[str, list[Problem]] = {}
    for p in problems:
        by_kind.setdefault(p.kind, []).append(p)
    for kind, ps in sorted(by_kind.items()):
        out.append(f"- {PROBLEM_LABELS[kind]}: {len(ps)}")
        for p in ps[:EXAMPLES]:
            out.append(f"  - `{p.path}`" + (f" ({p.detail})" if p.detail else ""))
    out.append("")

    if result.warnings:
        out.append("## تحذيرات")
        out.append("")
        out += [f"- ⚠ {w}" for w in result.warnings]
        out.append("")

    out.append("## الأسامي الأصلية في كل مصدر")
    out.append("")
    out += names_table(name_rows)
    out.append("")
    return "\n".join(out)
