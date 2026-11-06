"""T10: حساب التكملة من last.pt لو Colab فصل (النوت بوك بيستخدمه، ومتختبر من غير GPU).

Ultralytics بيعيد حد الوقت (time) كله من الأول بعد التكملة، وفي وضع الوقت بيقارن عدد epochs الجلسة الجديدة
برقم الـ epoch من أول التدريب، فبيقف بدري. عشان كده في التكملة بنلغي وضع الوقت، ونحط عدد epochs بيكمّل الوقت اللي فاضل.
"""

from __future__ import annotations

import csv
import math
from pathlib import Path


def read_times(results_csv: Path) -> list[float]:
    """عمود time من results.csv (ثواني من أول الجلسة، وبيرجع صفر بعد كل تكملة)."""
    with open(results_csv, encoding="utf-8") as f:
        rows = [{k.strip(): v for k, v in r.items()} for r in csv.DictReader(f)]
    return [float(r["time"]) for r in rows]


def seconds_used(times: list[float]) -> float:
    """وقت التدريب كله: آخر قيمة في كل جلسة (الجلسة الجديدة بتبدأ لما الرقم يقل)."""
    return sum(a for a, b in zip(times, times[1:] + [0.0]) if b < a)


def resume_epochs(times: list[float], max_hours: float) -> int:
    """العدد الكلي للـ epochs (من أول التدريب) اللي يخلّص في الوقت الباقي من max_hours. epoch واحدة زيادة على الأقل."""
    done = len(times)
    if not done:
        return 1
    used = seconds_used(times)
    left = max(0.0, max_hours * 3600 - used)
    return done + max(1, math.floor(left / (used / done)))
