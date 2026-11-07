import csv

import pytest
import yaml

import prepare_data
from ain_data.config import DEFAULT_CLASSES, DEFAULT_CONFIG

from .conftest import FIXTURE_CLASSES, write_image


def random_test_config(where) -> str:
    """نسخة من data_config.yaml بالاختيار العشوائي للاختبار (T05/T10a)، عشان الصور الوهمية مش من فولدر اختبار."""
    path = where / "random_test_config.yaml"
    text = DEFAULT_CONFIG.read_text(encoding="utf-8")
    assert "test_from_folder: true" in text
    path.write_text(text.replace("test_from_folder: true", "test_from_folder: false"), encoding="utf-8")
    return str(path)


def run(sources, out, *extra, classes=FIXTURE_CLASSES, which=("kaggle", "roboflow", "ours")):
    args = [] if "--config" in extra else ["--config", random_test_config(sources.parent)]
    for name in which:
        args += ["--ours", str(sources / name)] if name == "ours" else ["--source", f"{name}={sources / name}"]
    return prepare_data.run(args + ["--out", str(out), "--classes", str(classes), *extra])


def test_full_run_writes_yolo_dataset_and_report(sources, tmp_path, capsys):
    out = tmp_path / "out"
    assert run(sources, out) == prepare_data.EXIT_OK
    data = yaml.safe_load((out / "data.yaml").read_text(encoding="utf-8"))
    assert list(data["names"].values())[0] == "egp5_paper" and len(data["names"]) == 9
    assert data["test"] == "images/test"
    for split in ("train", "val", "test"):
        images = sorted(p.stem for p in (out / "images" / split).iterdir())
        labels = sorted(p.stem for p in (out / "labels" / split).iterdir())
        assert images == labels and images, split
    rows = list(csv.DictReader(open(out / "manifest.csv", encoding="utf-8")))
    assert len(rows) == 36  # 38 صورة - k07 (من غير مربعات) - k06 (فيها coin)
    assert {r["source"] for r in rows if r["split"] == "test"} == {"ours"}
    assert next(r for r in rows if "IMG_9999" in r["original"])["dropped"] == "unnamed"
    # ملف مربعات: الفئة egp200_paper رقمها 5
    poly = next(r for r in rows if "IMG_011" in r["original"])
    line = (out / "labels" / poly["split"] / poly["file"]).with_suffix(".txt").read_text()
    assert line.split()[0] == "5"
    # الفئات القليلة اتكررت في التدريب بس، بنفس المربعات
    repeated = [r for r in rows if r["repeat"] and int(r["repeat"]) > 1]
    assert repeated and all(r["split"] == "train" for r in repeated)
    for r in repeated:
        copy = out / "images" / "train" / f"rep{r['repeat']}_{r['file']}"
        assert copy.is_file()
        assert (out / "labels" / "train" / copy.with_suffix(".txt").name).read_text() == (
            out / "labels" / "train" / r["file"]
        ).with_suffix(".txt").read_text()
    copies = sum(int(r["repeat"]) - 1 for r in rows if r["repeat"])
    assert len(list((out / "images" / "train").iterdir())) == sum(r["split"] == "train" for r in rows) + copies
    report = (out / "report.md").read_text(encoding="utf-8")
    assert "## فئات صورها بتتكرر في التدريب" in report
    for ar in ("خمسة جنيه", "مية جنيه", "عشرة جنيه بلاستيك", "مش فلوس مصرية"):
        assert f"| {ar} (`" in report
    assert "⚠ مفيش صور اختبار" in report
    assert "### الإضاءة" in report and "sunny" in report
    assert "✓ الداتا جاهزة" in capsys.readouterr().out


def test_unconfirmed_names_stop_before_writing(sources, tmp_path, capsys, unconfirmed_classes):
    """أسامي لسه مش متأكدة: لازم يقف قبل التدريب ويقول الأسامي."""
    out = tmp_path / "out"
    code = run(sources, out, classes=unconfirmed_classes, which=("kaggle", "roboflow"))
    assert code == prepare_data.EXIT_UNCONFIRMED
    err = capsys.readouterr().err
    assert "لسه مش متأكدة" in err
    assert "roboflow: '10 front' (3 مربع) -> egp10_paper" in err
    assert "kaggle: 'coin' (1 مربع) -> ignore" in err
    assert not out.exists()


def test_unconfirmed_name_is_printed_with_its_note(sources, tmp_path, capsys, unconfirmed_classes):
    code = run(sources, tmp_path / "out", classes=unconfirmed_classes, which=("roboflow",))
    assert code == prepare_data.EXIT_UNCONFIRMED
    err = capsys.readouterr().err
    assert "'50 front'" in err and "egp50_paper" in err and "بص على عينة صور" in err


def test_real_table_roboflow_numbers_are_class_ids_not_values(tmp_path):
    """تصدير Roboflow بأرقام: "5" لازم تبقى ميتين و"10" خمسين، مش خمسة وعشرة."""
    root = tmp_path / "rf"
    for i, cls in enumerate([5, 10, 12]):  # رقم السطر في data.yaml
        write_image(root / "train" / "images" / f"a{i}.jpg", i + 1)
        (root / "train" / "labels").mkdir(parents=True, exist_ok=True)
        (root / "train" / "labels" / f"a{i}.txt").write_text(f"{cls} 0.5 0.5 0.5 0.5\n")
    (root / "data.yaml").write_text("names: [" + ", ".join(f"'{n}'" for n in range(14)) + "]\n")
    out = tmp_path / "out"
    assert prepare_data.run(["--source", f"roboflow={root}", "--out", str(out)]) == prepare_data.EXIT_OK
    manifest = (out / "manifest.csv").read_text(encoding="utf-8")
    assert "egp200_paper:back" in manifest and "egp50_paper:back" in manifest and "egp10_polymer:unknown" in manifest
    assert "egp5_paper" not in manifest and "egp10_paper" not in manifest


def test_list_names_prints_mapping_and_writes_nothing(sources, tmp_path, capsys, unconfirmed_classes):
    out = tmp_path / "out"
    assert run(sources, out, "--list-names", classes=unconfirmed_classes) == prepare_data.EXIT_OK
    printed = capsys.readouterr().out
    assert "| roboflow | `10 front` | 3 | egp10_paper | وش | ⚠ لسه مش متأكد |" in printed
    # اسم مش في الجدول: بيظهر بتخمين، ومعاه سطر جاهز يتبعت لـ Claude Code
    assert "| صورنا | `10 polymer front` | 5 | تخمين: egp10_polymer؟ | — | ✗ مش في الجدول |" in printed
    assert '- {name: "10 polymer front", source: ours, class: egp10_polymer, side: unknown, confirmed: false}  # تخمين' in printed
    assert "مفيش حاجة اتكتبت" in printed
    assert not out.exists()


def test_unknown_name_stops(sources, tmp_path, capsys):
    (sources / "kaggle" / "k01.xml").write_text(
        (sources / "kaggle" / "k01.xml").read_text().replace("<name>50</name>", "<name>500</name>")
    )
    out = tmp_path / "out"
    assert run(sources, out) == prepare_data.EXIT_UNKNOWN_NAME
    assert "kaggle: '500' (1 مربع)" in capsys.readouterr().err
    assert not out.exists()


def test_same_input_same_output(sources, tmp_path):
    a, b = tmp_path / "a", tmp_path / "b"
    assert run(sources, a) == run(sources, b) == prepare_data.EXIT_OK
    read = lambda p: [(r["original"], r["split"], r["dropped"]) for r in csv.DictReader(open(p / "manifest.csv", encoding="utf-8"))]
    assert read(a) == read(b)


def _source(root, names, labels):
    """مصدر YOLO صغير: labels = [(رقم الصورة/pattern، رقم الاسم)]."""
    (root / "labels").mkdir(parents=True)
    for pattern, idx in labels:
        write_image(root / "images" / f"p{pattern}.jpg", pattern)
        (root / "labels" / f"p{pattern}.txt").write_text(f"{idx} 0.5 0.5 0.5 0.5\n")
    (root / "data.yaml").write_text("names: [" + ", ".join(f"'{n}'" for n in names) + "]\n")


def test_two_levels_skip_bad_sources_and_keep_the_strong_copy(sources, tmp_path, capsys):
    """T10: مصدر من غير مربعات أو بأسامي جديدة بيتعدّى بسببه، ونفس الصورة في مصدرين نسخة القوي بتفضل."""
    table = tmp_path / "classes.yaml"
    table.write_text(FIXTURE_CLASSES.read_text(encoding="utf-8") .replace(
        "aliases:", 'aliases:\n  - {name: "50Egp", source: extra_ok, class: egp50_paper, side: unknown, confirmed: true}'),
        encoding="utf-8")
    _source(tmp_path / "extra_ok", ["50Egp"], [(1, 0), (500, 0), (501, 0)])  # p1 نفس صورة k01 في kaggle
    _source(tmp_path / "extra_new", ["50 pounds"], [(600, 0)])  # اسم جديد
    (tmp_path / "classify" / "50").mkdir(parents=True)  # تصنيف بس: فولدر لكل فئة من غير مربعات
    write_image(tmp_path / "classify" / "50" / "a.jpg", 700)
    out = tmp_path / "out"
    args = ["--source", f"kaggle={sources / 'kaggle'}", "--source", f"roboflow={sources / 'roboflow'}",
            "--extra", f"extra_ok={tmp_path / 'extra_ok'}", "--extra", f"extra_new={tmp_path / 'extra_new'}",
            "--extra", f"classify={tmp_path / 'classify'}", "--extra", f"missing={tmp_path / 'nope'}",
            "--out", str(out), "--classes", str(table)]
    assert prepare_data.run(args) == prepare_data.EXIT_OK
    printed = capsys.readouterr().out
    assert "تخمين: egp50_paper؟" in printed  # الاسم الجديد اتخمّن في الوقفة 2
    status = {r["source"]: r for r in csv.DictReader(open(out / "sources.csv", encoding="utf-8"))}
    assert status["extra_ok"]["used"] == "True"
    assert status["extra_new"]["used"] == "False" and "مش في classes.yaml" in status["extra_new"]["reason"]
    assert status["classify"]["used"] == "False" and "مربعات" in status["classify"]["reason"]
    assert status["missing"]["used"] == "False" and "مش موجود" in status["missing"]["reason"]
    rows = list(csv.DictReader(open(out / "manifest.csv", encoding="utf-8")))
    copy = next(r for r in rows if r["original"] == "extra_ok/images/p1.jpg")
    assert copy["dropped"] == "cross_copy"  # kaggle مصدر قوي، فنسخته بتفضل
    assert next(r for r in rows if r["original"] == "kaggle/k01.jpg")["dropped"] == ""
    assert status["extra_ok"]["kept"] == "2" and status["extra_ok"]["cross"] == "1"
    report = (out / "report.md").read_text(encoding="utf-8")
    assert "## المصادر" in report and "| extra_new | إضافي | ✗ لأ |" in report


def test_unknown_name_in_a_strong_source_stops(tmp_path, capsys):
    _source(tmp_path / "newsrc", ["0", "1"], [(1, 0), (2, 1)])
    code = prepare_data.run(["--source", f"newsrc={tmp_path / 'newsrc'}", "--out", str(tmp_path / "out")])
    assert code == prepare_data.EXIT_UNKNOWN_NAME
    captured = capsys.readouterr()
    assert "newsrc: '0'" in captured.err
    assert '- {name: "0", source: newsrc, class: ???' in captured.out  # الأرقام مابتتخمّنش


def test_source_names_must_be_simple_and_different(tmp_path):
    with pytest.raises(SystemExit):
        prepare_data.run(["--source", f"Banha!={tmp_path}"])
    with pytest.raises(SystemExit):
        prepare_data.run(["--source", f"a={tmp_path}", "--extra", f"a={tmp_path}"])


def test_broken_or_mixed_names_file_skips_only_that_source(sources, tmp_path):
    """مصدر ملف أساميه بايظ، أو فيه كذا ملف أسامي مختلفين: بيتعدّى بسببه، والباقي بيكمّل."""
    _source(tmp_path / "bad", ["50Egp"], [(800, 0)])
    (tmp_path / "bad" / "data.yaml").write_text("names: [a, b")
    _source(tmp_path / "mixed", ["50Egp"], [(801, 0)])
    (tmp_path / "mixed" / "inner").mkdir()
    (tmp_path / "mixed" / "inner" / "data.yaml").write_text("names: ['100Egp']\n")
    csv_path = tmp_path / "sources.csv"
    args = ["--source", f"kaggle={sources / 'kaggle'}", "--extra", f"bad={tmp_path / 'bad'}",
            "--extra", f"mixed={tmp_path / 'mixed'}", "--out", str(tmp_path / "out"),
            "--classes", str(FIXTURE_CLASSES), "--sources-csv", str(csv_path)]
    assert prepare_data.run(args) == prepare_data.EXIT_OK
    status = {r["source"]: r for r in csv.DictReader(open(csv_path, encoding="utf-8"))}
    assert status["kaggle"]["used"] == "True"
    assert status["bad"]["used"] == "False" and "بايظ" in status["bad"]["reason"]
    assert status["mixed"]["used"] == "False" and "أكتر من ملف أسامي" in status["mixed"]["reason"]


def test_extra_source_with_unconfirmed_name_is_skipped_and_table_is_written_at_pause(sources, tmp_path, unconfirmed_classes):
    """الإضافي اللي فيه اسم مش متأكد بيتعدّى. والقوي بيوقف (الوقفة 2)، وجدول المصادر بيتكتب برضه."""
    csv_path = tmp_path / "sources.csv"
    args = ["--source", f"roboflow={sources / 'roboflow'}", "--extra", f"kaggle={sources / 'kaggle'}",
            "--out", str(tmp_path / "out"), "--classes", str(unconfirmed_classes), "--sources-csv", str(csv_path)]
    assert prepare_data.run(args) == prepare_data.EXIT_UNCONFIRMED
    status = {r["source"]: r for r in csv.DictReader(open(csv_path, encoding="utf-8"))}
    assert status["kaggle"]["used"] == "False" and "مش متأكدة" in status["kaggle"]["reason"]
    assert not (tmp_path / "out").exists()


def test_no_source_with_boxes_has_its_own_exit_code(tmp_path):
    (tmp_path / "classify" / "50").mkdir(parents=True)
    write_image(tmp_path / "classify" / "50" / "a.jpg", 700)
    code = prepare_data.run(["--source", f"x={tmp_path / 'classify'}", "--out", str(tmp_path / "out")])
    assert code == prepare_data.EXIT_NO_DATA


def test_counts_per_source_with_two_ours_folders(sources, tmp_path):
    ours2 = tmp_path / "ours2"
    _source(ours2, ["foreign"], [(900, 0)])
    (ours2 / "images" / "p900.jpg").rename(ours2 / "images" / "N050_20261201_day_01.jpg")
    (ours2 / "labels" / "p900.txt").rename(ours2 / "labels" / "N050_20261201_day_01.txt")
    out = tmp_path / "out"
    args = ["--source", f"kaggle={sources / 'kaggle'}", "--ours", str(sources / "ours"), "--ours", str(ours2),
            "--out", str(out), "--classes", str(FIXTURE_CLASSES)]
    assert prepare_data.run(args) == prepare_data.EXIT_OK
    rows = list(csv.DictReader(open(out / "manifest.csv", encoding="utf-8")))
    status = {r["label"]: r for r in csv.DictReader(open(out / "sources.csv", encoding="utf-8"))}
    assert set(status) == {"kaggle", "ours1", "ours2"}
    for label, s in status.items():
        kept = sum(1 for r in rows if r["original"].startswith(label + "/") and not r["dropped"])
        assert int(s["kept"]) == kept, label
    assert status["ours2"]["kept"] == "1"
