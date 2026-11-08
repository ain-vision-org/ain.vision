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


def test_parse_version_and_status():
    out = '{"status": "ready", "current_version_number": 2}'
    assert tu.parse_version(out) == 2 and tu.parse_status(out) == "ready"
    assert tu.parse_version("Dataset URL ...\n{\"current_version_number\":12}\n") == 12
    assert tu.parse_version('{"current_version_number": 0}') is None  # kagglesdk بيرجّع 0 لو مش معروف
    assert tu.parse_version("404 Client Error") is None and tu.parse_version(None) is None
    assert tu.parse_status('{"status": "pending"}') == "pending" and tu.parse_status("") is None


READY = (0, '{"status": "ready", "current_version_number": 2}')


def _packed(tmp_path, max_bytes=150):
    """داتا وهمية صغيرة (زي prepare_data.py) متقسّمة أجزاء صغيرة، زي ما prepare_colab بيرفعها على Kaggle."""
    from ain_data import kaggle_pack as kp

    data = tmp_path / "data"
    for split in ("train", "val"):
        for i in range(3):
            (data / "images" / split).mkdir(parents=True, exist_ok=True)
            (data / "labels" / split).mkdir(parents=True, exist_ok=True)
            (data / "images" / split / f"{i}.jpg").write_bytes(bytes([i]) * 60)
            (data / "labels" / split / f"{i}.txt").write_text("0 0.5 0.5 0.2 0.2\n")
    (data / "data.yaml").write_text("names: [a]\n")
    (data / "manifest.csv").write_text("split,file\n")
    (data / "report.md").write_text("r")
    out = tmp_path / "kaggle"
    kp.pack_for_kaggle(data, out, max_bytes=max_bytes)
    return data, out


def _fake_cli(kaggle_dir, calls, status=READY, versioned_ok=True, broken=()):
    """kaggle وهمي: status، و`download X -f NAME -p DIR` بينسخ الملف من kaggle_dir (لو موجود)."""
    import shutil

    def run(args):
        calls.append(args)
        if args[1] == "status":
            return status
        handle, name = args[2], args[args.index("-f") + 1]
        dest = args[args.index("-p") + 1]
        if handle.endswith("/2") and not versioned_ok:
            return 1, "404 Client Error: Not Found"
        src = kaggle_dir / name
        if not src.is_file() or name in broken:
            return 1, f"source was not found ({name})"
        shutil.copy(src, dest)
        return 0, ""
    return run


def test_download_file_by_file_with_the_version(tmp_path):
    data, kaggle_dir = _packed(tmp_path)
    calls = []
    method, version = tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", _fake_cli(kaggle_dir, calls))
    assert (method, version) == ("kaggle file by file (version 2)", 2)
    got = sorted(p.relative_to(tmp_path / "d").as_posix() for p in (tmp_path / "d").rglob("*") if p.is_file())
    want = sorted(p.relative_to(data).as_posix() for p in data.rglob("*") if p.is_file())
    assert got == sorted(want + ["shards.json"])  # كل الملفات رجعت، والأجزاء اتمسحت بعد ما اتفكّت
    assert all(c[1] == "status" or (c[2] == "ainvision/ain-money-data/2" and "-f" in c) for c in calls)
    assert not any(c[1] == "download" and "-f" not in c for c in calls)  # عمره ما بيطلب الداتا كلها


def test_download_retries_without_the_version(tmp_path):
    """-f data.yaml نجح مع صاحب المشروع من غير رقم نسخة: لو الرقم مش شغال بنجرّب من غيره."""
    _, kaggle_dir = _packed(tmp_path)
    calls = []
    method, version = tu.download_prepared("ainvision/ain-money-data", tmp_path / "d",
                                           _fake_cli(kaggle_dir, calls, versioned_ok=False))
    assert method == "kaggle file by file (newest version)" and version == 2
    assert (tmp_path / "d" / "images" / "val" / "2.jpg").is_file()


def test_download_old_dataset_without_shards_says_run_prepare_again(tmp_path):
    import pytest

    old = tmp_path / "old"
    old.mkdir()
    (old / "data.yaml").write_text("names: [a]\n")  # 32 ألف ملف لوحده ومفيش shards.json
    with pytest.raises(RuntimeError, match="run prepare_colab.ipynb again"):
        tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", _fake_cli(old, []))


def test_download_not_ready_stops_with_a_clear_message(tmp_path):
    import pytest

    _, kaggle_dir = _packed(tmp_path)
    cli = _fake_cli(kaggle_dir, [], status=(0, '{"status": "pending", "current_version_number": 2}'))
    with pytest.raises(RuntimeError, match="not ready on Kaggle yet"):
        tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", cli)


def test_download_a_missing_part_says_which(tmp_path):
    import pytest

    _, kaggle_dir = _packed(tmp_path)
    with pytest.raises(RuntimeError, match=r"part 2/\d+ \(ain-data-001.bin\)"):
        tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", _fake_cli(kaggle_dir, [], broken=("ain-data-001.bin",)))


def test_download_exit_0_but_another_name_says_what_arrived(tmp_path):
    """الأداة خرجت 0 بس الملف نزل باسم تاني: الرسالة لازم تقول إيه اللي نزل، مش فاضية."""
    import pytest

    _, kaggle_dir = _packed(tmp_path)
    good = _fake_cli(kaggle_dir, [])

    def cli(args):
        if "-f" in args and args[args.index("-f") + 1] == "ain-data-000.bin":
            dest = args[args.index("-p") + 1]
            (tmp_path / "d" / "ain-data-000.bin.zip").write_text("wrapped")  # اسم تاني
            return 0, ""
        return good(args)

    with pytest.raises(RuntimeError, match=r"files here: .*ain-data-000.bin.zip"):
        tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", cli)
