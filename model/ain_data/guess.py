"""T10: تخمين فئة لاسم جديد مش في classes.yaml (زي "50Egp" أو "100 pounds" أو "عشرين جنيه").

التخمين بيظهر بس في الوقفة 2 جنب عينة الصور، عشان صاحب المشروع يبعته لـ Claude Code يحطه في classes.yaml
بـ confirmed: false. عمره ما بيدخل التدريب لوحده.
الاسم اللي رقم بس (زي "5") مابيتخمّنش: في Roboflow ده غالبًا رقم الفئة مش قيمة الفلوس.
"""

from __future__ import annotations

import re

from .config import normalize_name

VALUES = (200, 100, 50, 20, 10, 5)
_WORDS = {
    "خمسه": 5, "خمسة": 5, "five": 5,
    "عشره": 10, "عشرة": 10, "ten": 10,
    "عشرين": 20, "twenty": 20,
    "خمسين": 50, "fifty": 50,
    "ميه": 100, "مية": 100, "مائة": 100, "مائه": 100, "hundred": 100,
    "ميتين": 200, "مائتين": 200, "مايتين": 200,
}
_COIN = re.compile(r"(0\.25|0\.5|0\.50|\b25 ?pt\b|\b50 ?pt\b|piast|قرش|coin|عمله|عملة|\b1 ?(pound|egp|le)\b|^1 ?جنيه)")
_POLYMER = re.compile(r"(new|plastic|polymer|بلاستيك|جديد)")


def guess(name: str) -> str | None:
    """class_id أو "ignore" (فكة) أو None (مش عارف)."""
    text = normalize_name(name)
    if text.isdigit():
        return None
    if _COIN.search(text):
        return "ignore"
    if "two hundred" in text:
        value = 200
    else:
        numbers = [int(n) for n in re.findall(r"\d+", text) if int(n) in VALUES]
        words = [v for w, v in _WORDS.items() if w in text.split()]
        found = set(numbers) | set(words)
        if len(found) != 1:
            return None
        value = found.pop()
    if value in (10, 20) and _POLYMER.search(text):
        return f"egp{value}_polymer"
    return f"egp{value}_paper"


def yaml_line(source: str, name: str, guessed: str | None) -> str:
    """سطر جاهز لـ classes.yaml (صاحب المشروع بيبعته لـ Claude Code)."""
    if guessed == "ignore":
        return f'  - {{name: "{name}", source: {source}, confirmed: false}}  # ignore؟ (فكة)'
    target = guessed or "???"
    return f'  - {{name: "{name}", source: {source}, class: {target}, side: unknown, confirmed: false}}' + (
        "  # تخمين" if guessed else "  # مش عارف: بص على الصور")
