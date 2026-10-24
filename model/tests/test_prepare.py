import csv

import yaml

import prepare_data
from ain_data.config import DEFAULT_CLASSES

from .conftest import FIXTURE_CLASSES, write_image


def run(sources, out, *extra, classes=FIXTURE_CLASSES, which=("kaggle", "roboflow", "ours")):
    args = []
    for name in which:
        args += [f"--{name}", str(sources / name)]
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
    assert prepare_data.run(["--roboflow", str(root), "--out", str(out)]) == prepare_data.EXIT_OK
    manifest = (out / "manifest.csv").read_text(encoding="utf-8")
    assert "egp200_paper:back" in manifest and "egp50_paper:back" in manifest and "egp10_polymer:unknown" in manifest
    assert "egp5_paper" not in manifest and "egp10_paper" not in manifest


def test_list_names_prints_mapping_and_writes_nothing(sources, tmp_path, capsys, unconfirmed_classes):
    out = tmp_path / "out"
    assert run(sources, out, "--list-names", classes=unconfirmed_classes) == prepare_data.EXIT_OK
    printed = capsys.readouterr().out
    assert "| Roboflow | `10 front` | 3 | egp10_paper | وش | ⚠ لسه مش متأكد |" in printed
    assert "| صورنا | `10 polymer front` | 5 | — | — | ✗ مش في الجدول |" in printed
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
