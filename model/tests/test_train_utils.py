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


def test_parse_version_and_status():
    out = '{"status": "ready", "current_version_number": 2}'
    assert tu.parse_version(out) == 2 and tu.parse_status(out) == "ready"
    assert tu.parse_version("Dataset URL ...\n{\"current_version_number\":12}\n") == 12
    assert tu.parse_version('{"current_version_number": 0}') is None  # kagglesdk بيرجّع 0 لو مش معروف
    assert tu.parse_version("404 Client Error") is None and tu.parse_version(None) is None
    assert tu.parse_status('{"status": "pending"}') == "pending" and tu.parse_status("") is None


READY = (0, '{"status": "ready", "current_version_number": 2}')


def _fake_cli(responses, calls, whole_files=None, single_ok=()):
    """responses: (status، الداتا كلها) -> (كود، ناتج). single_ok: الملفات اللي التنزيل ملف ملف بينجح فيها."""
    import pathlib

    def run(args):
        calls.append(args)
        if args[1] == "status":
            return responses["status"]
        dest = pathlib.Path(args[args.index("-p") + 1])
        if "-f" in args:
            name = args[args.index("-f") + 1]
            if name in single_ok:
                (dest / name).write_text("x")
                return 0, ""
            return 1, f"404 Client Error: Not Found ({name})"
        code, out = responses["download"]
        if code == 0:
            for name in whole_files or ():
                (dest / name).write_text("x")
        return code, out
    return run


def test_download_asks_for_the_version_then_downloads_it(tmp_path):
    """من غير رقم النسخة Kaggle رجّع 404 للداتا الخاصة: لازم ننزّل owner/slug/N."""
    calls = []
    cli = _fake_cli({"status": READY, "download": (0, "")}, calls, ["data.yaml"])
    method, version = tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", cli, lambda h: 1 / 0)
    assert (method, version) == ("kaggle", 2)
    assert calls[0][-1] == "json(status,current_version_number)"
    assert calls[1][:3] == ["datasets", "download", "ainvision/ain-money-data/2"]
    assert (tmp_path / "d" / "data.yaml").is_file()


def test_download_not_ready_stops_with_a_clear_message(tmp_path):
    import pytest

    cli = _fake_cli({"status": (0, '{"status": "pending", "current_version_number": 2}'), "download": (0, "")}, [])
    with pytest.raises(RuntimeError, match="not ready on Kaggle yet"):
        tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", cli, lambda h: 1 / 0)


def test_download_whole_fails_file_by_file_works(tmp_path):
    """الـ 404 على الداتا كلها حتى بالنسخة: ملف ملف طلب تاني (file_name) مش محتاج الـ zip الكامل."""
    calls = []
    cli = _fake_cli({"status": READY, "download": (1, "404 Client Error: Not Found")}, calls,
                    single_ok=tu.REQUIRED_FILES + ("report.md",))
    method, version = tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", cli, lambda h: 1 / 0)
    assert (method, version) == ("kaggle (file by file)", 2)
    assert {p.name for p in (tmp_path / "d").iterdir()} == set(tu.REQUIRED_FILES) | {"report.md"}
    assert all(c[2] == "ainvision/ain-money-data/2" for c in calls[1:])


def test_download_falls_back_to_kagglehub(tmp_path):
    calls, handles = [], []
    cli = _fake_cli({"status": READY, "download": (1, "404 Client Error: Not Found")}, calls)
    hub = tmp_path / "hub"
    hub.mkdir()
    (hub / "images.zip").write_text("z")

    def hub_download(handle):
        handles.append(handle)
        return str(hub)

    method, version = tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", cli, hub_download)
    assert (method, version) == ("kagglehub", 2)
    assert handles == ["ainvision/ain-money-data/versions/2"]
    assert (tmp_path / "d" / "images.zip").is_file()


def test_download_version_known_but_every_way_404s_says_why(tmp_path):
    """اللي حصل فعلًا ممكن يتكرر بالنسخة: الرسالة فيها سبب كل طريقة، ومن غير «version number» غلط."""
    import pytest

    cli = _fake_cli({"status": READY, "download": (1, "404 Client Error: Not Found")}, [])

    def hub_download(handle):
        raise RuntimeError("404 Client Error: Not Found (kagglehub)")

    with pytest.raises(RuntimeError) as err:
        tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", cli, hub_download)
    text = str(err.value)
    assert "kaggle datasets download ainvision/ain-money-data/2" in text
    assert "file by file: images.zip" in text and "kagglehub: 404" in text
    assert "version number:" not in text


def test_download_without_version_and_all_ways_failing_says_why(tmp_path):
    import pytest

    calls = []
    cli = _fake_cli({"status": (1, "403 Forbidden"), "download": (1, "404 Client Error: Not Found")}, calls)

    def hub_download(handle):
        assert handle == "ainvision/ain-money-data"  # من غير رقم نسخة
        raise PermissionError("not allowed")

    with pytest.raises(RuntimeError) as err:
        tu.download_prepared("ainvision/ain-money-data", tmp_path / "d", cli, hub_download)
    text = str(err.value)
    assert "403 Forbidden" in text and "404 Client Error" in text and "kagglehub: not allowed" in text
    assert calls[1][2] == "ainvision/ain-money-data"
