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


def _zip(path, files):
    import zipfile
    with zipfile.ZipFile(path, "w") as z:
        for name, text in files.items():
            z.writestr(name, text)


def test_unpack_inner_zips_both_layouts(tmp_path):
    """Kaggle بيرجّع images.zip وlabels.zip: جوه الـ zip ممكن الملفات على طول، أو جوه فولدر بنفس الاسم."""
    _zip(tmp_path / "images.zip", {"train/a.jpg": "x", "val/b.jpg": "y"})
    _zip(tmp_path / "labels.zip", {"labels/train/a.txt": "0 0.5 0.5 0.1 0.1\n"})
    (tmp_path / "data.yaml").write_text("names: [a]\n")
    assert tu.unpack_inner_zips(tmp_path) == ["images", "labels"]
    assert (tmp_path / "images" / "train" / "a.jpg").read_text() == "x"
    assert (tmp_path / "labels" / "train" / "a.txt").is_file()
    assert not list(tmp_path.glob("*.zip")) and not list(tmp_path.glob(".*_tmp"))
    assert tu.unpack_inner_zips(tmp_path) == []  # تاني مرة: مفيش حاجة


def test_check_same_data_stops_on_another_split(tmp_path):
    """التكملة أو TRAINED_RUN على نسخة داتا تانية (prepare_colab اشتغل تاني): لازم يوقف، وإلا الأرقام تبقى أحسن من الحقيقة."""
    import pytest

    downloaded = tmp_path / "manifest.csv"
    downloaded.write_text("split,file\ntrain,a.jpg\nval,b.jpg\n")
    run = tmp_path / "run"
    run.mkdir()
    assert tu.check_same_data(downloaded, [run]) == tu.data_fingerprint(downloaded)  # مفيش محفوظ: يكمّل
    (run / "data_manifest.csv").write_text(downloaded.read_text())
    assert tu.check_same_data(downloaded, [run, tmp_path / "missing"]) == tu.data_fingerprint(downloaded)
    (run / "data_manifest.csv").write_text("split,file\ntrain,b.jpg\nval,a.jpg\n")  # نفس الصور، تقسيم تاني
    with pytest.raises(RuntimeError, match="another version of the data"):
        tu.check_same_data(downloaded, [run])
