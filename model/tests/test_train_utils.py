"""T10: التكملة من last.pt بالوقت اللي فاضل بس."""

from __future__ import annotations

import train_utils as tu


def test_seconds_used_adds_each_session():
    assert tu.seconds_used([100, 200, 300]) == 300  # جلسة واحدة
    assert tu.seconds_used([100, 200, 50, 150, 30]) == 200 + 150 + 30  # فصل مرتين
    assert tu.seconds_used([]) == 0


def test_resume_epochs_counts_from_the_start_of_training():
    # 20 epoch في ساعتين (6 دقايق للواحدة)، والحد 3.5 ساعة: فاضل ساعة ونص = 15 epoch، يعني 35 من الأول
    times = [360.0 * (i + 1) for i in range(20)]
    assert tu.resume_epochs(times, 3.5) == 35
    # الوقت خلص: epoch واحدة زيادة بس عشان التكملة ماتقعش
    assert tu.resume_epochs(times, 1.0) == 21
    assert tu.resume_epochs([], 3.5) == 1


def test_resume_epochs_after_two_disconnects():
    times = [600.0 * (i + 1) for i in range(6)] + [600.0 * (i + 1) for i in range(6)]  # جلستين، كل واحدة ساعة
    assert tu.resume_epochs(times, 3.5) == 12 + 9  # فاضل ساعة ونص، والـ epoch بـ 10 دقايق = 9
