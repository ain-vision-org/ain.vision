"""فحص شكل model/train_colab.ipynb (من غير ما يشتغل): شرح قبل كل خلية كود، ومفيش نتايج، والمفاتيح من Secrets بس."""

from __future__ import annotations

import ast
import json
import re
from pathlib import Path

NOTEBOOK = Path(__file__).resolve().parent.parent / "train_colab.ipynb"
CELLS = json.loads(NOTEBOOK.read_text(encoding="utf-8"))["cells"]
KEY_NAMES = {"KAGGLE_API_TOKEN", "GH_TOKEN"}  # T10c: Roboflow مش محتاجينه (الداتا جاهزة على Kaggle)


def source(cell) -> str:
    s = cell["source"]
    return s if isinstance(s, str) else "".join(s)


def code_cells():
    return [source(c) for c in CELLS if c["cell_type"] == "code"]


def test_first_cell_is_arabic_steps_with_exact_key_names():
    first = source(CELLS[0])
    assert CELLS[0]["cell_type"] == "markdown" and "خطوات التشغيل" in first
    for name in KEY_NAMES:
        assert f"`{name}`" in first
    assert "Contents: Read-only" in first
    assert "train_colab_results.ipynb" in first  # النسخة بالنتايج على Drive
    assert "`ain-money-data`" in first and "prepare_colab.ipynb" in first and "Save a copy in GitHub" in first
    assert "ROBOFLOW_API_KEY" not in first


def test_every_code_cell_has_a_short_explanation_before_it():
    for i, cell in enumerate(CELLS):
        if cell["cell_type"] == "code":
            before = CELLS[i - 1]
            assert before["cell_type"] == "markdown", f"cell {i} has no explanation before it"
            text = re.sub(r"^#+ .*$", "", source(before), flags=re.M).strip()
            assert text.count(". ") + 1 <= 3, f"explanation before cell {i} is longer than 3 sentences"


def test_no_outputs_saved_on_git():
    for cell in CELLS:
        if cell["cell_type"] == "code":
            assert cell["outputs"] == [] and cell["execution_count"] is None


def test_keys_only_from_colab_secrets():
    code = "\n".join(code_cells())
    assert "get_secret(name)" in code
    assert "get_secret = userdata.get" in code and "get_secret = UserSecretsClient().get_secret" in code
    assert set(re.findall(r'"([A-Z_]+)"', code.split("KEY_NAMES = ")[1].split("\n")[0])) == KEY_NAMES
    assert not re.search(r"(api_key|KEY|TOKEN)\s*=\s*\"[^\"]+\"", code)  # مفيش مفتاح مكتوب


def test_code_cells_are_valid_python():
    for text in code_cells():
        # سطور ! أوامر shell في Colab، مش Python
        python = "\n".join("pass" if line.lstrip().startswith("!") else line for line in text.split("\n"))
        ast.parse(python)


def test_results_go_to_drive_not_lost_on_disconnect():
    code = "\n".join(code_cells())
    for name in ["RUN_DIR", "TFLITE", "PREDICTIONS", "METRICS"]:
        assert re.search(name + r' = f"\{SAVE\}/', code), name


def test_steps_in_order():
    code = "\n".join(code_cells())
    steps = ["get_secret(name)", "drive.mount", "git", "train_utils.download_prepared(",
             "names != load_classes().ids", "ev.train_box_counts(", ".train(", 'format="litert"', "ev.match_image",
             "ev.evaluate", "get_ipynb"]
    positions = [code.index(s) for s in steps]
    assert positions == sorted(positions)


def test_trained_run_skips_training():
    """لو Colab فصل بعد التدريب: TRAINED_RUN بيكمّل من الأوزان على CPU من غير تدريب تاني."""
    code = "\n".join(code_cells())
    assert 'TRAINED_RUN = ""' in code
    train_cell = next(c for c in code_cells() if ".train(" in c)
    assert train_cell.index("if TRAINED_RUN:") < train_cell.index(".train(")
    assert "RUN_DIR = TRAINED_RUN" in train_cell


def settings_cell() -> str:
    return code_cells()[0]


def test_t10_training_settings():
    """T10: yolo11n، وearly stopping وحد وقت، وaugmentation للورق البعيد، والداتا التالتة."""
    settings = settings_cell()
    assert 'MODEL_NAME = "yolo11n.pt"' in settings
    assert "PATIENCE = " in settings and "MAX_HOURS = " in settings
    assert "scale=0.75" in settings and "mosaic=1.0" in settings
    assert 'KAGGLE_DATASET = "ainvision/ain-money-data"' in settings  # T10c: الداتا من T10b
    train_cell = next(c for c in code_cells() if "model.train(" in c)
    for arg in ("patience=PATIENCE", "time=MAX_HOURS", "**AUGMENT", "project=SAVE"):
        assert arg in train_cell, arg



def test_t10c_data_comes_from_kaggle_not_from_sources():
    """T10c: مفيش تنزيل مصادر ولا تجهيز هنا: آخر نسخة من ain-money-data، وفئاتها لازم نفس classes.yaml بنفس الترتيب."""
    code = "\n".join(code_cells())
    for gone in ("STRONG_SOURCES", "EXTRA_SOURCES", "prepare_data.py", "Roboflow", "roboflow"):
        assert gone not in code, gone
    data_cell = next(c for c in code_cells() if "train_utils.download_prepared(" in c)
    # T10c: من غير رقم نسخة Kaggle رجّع 404، فالنسخة صريحة وkagglehub احتياطي (train_utils، متختبر لوحده)
    # T10c: Kaggle مابيعرفش يرجّع الداتا كلها (404)، فملف ملف: الأجزاء من prepare_colab (train_utils، متختبر لوحده)
    assert "train_utils.download_prepared(KAGGLE_DATASET, DATA_DIR, kaggle_cli)" in data_cell
    assert "timeout=3600" in data_cell  # مايعلّقش من غير مهلة
    assert "kagglehub" not in "\n".join(code_cells()) and "unpack_inner_zips" not in "\n".join(code_cells())
    assert "ain-data-000.bin" in source(CELLS[0]) and "run prepare_colab.ipynb again" in source(CELLS[0])
    assert "if names != load_classes().ids:" in data_cell  # التطبيق معتمد على الترتيب
    assert 'data["path"] = str(DATA_DIR)' in data_cell
    assert "SOURCES = ev.sources_from_manifest(" in code and 'f"{SAVE}/data_{name}"' in code


def test_t10c_report_has_ours_no_data_classes_and_test():
    code = "\n".join(code_cells())
    metrics = next(c for c in code_cells() if "ev.write_report(" in c)
    for part in ("ev.by_source_section(rows, SOURCES, settings, result)", "ev.no_data_section(TRAIN_COUNTS)",
                 'ev.test_section(test_rows, settings, settings["test_min_images"])', "intro=INTRO", "extra=EXTRA"):
        assert part in metrics, part
    assert "{settings['temporary_high']:.2f} مؤقت" in metrics  # الرقم من data_config.yaml، مش مكتوب بإيده
    assert "0.90" not in metrics
    assert "مفيش صور مننا في المراجعة" in metrics  # الجدول مايختفيش من غير ما حد ياخد باله
    predictions = next(c for c in code_cells() if "def write_predictions" in c)
    assert 'write_predictions(TFLITE, PREDICTIONS_TEST, split="test")' in predictions
    assert 'int(split != "val" or image in clean)' in predictions
    assert "ev.train_box_counts(DATA_DIR" in code


def test_resume_from_last_pt_in_the_same_drive_folder():
    """لو Colab فصل في النص: Run all بيكمّل من last.pt في نفس فولدر Drive، والتدريب اللي خلص بيتعلّم DONE."""
    code = "\n".join(code_cells())
    assert 'RUNS_ROOT = "/content", "/content/drive/MyDrive/ain/T10c"' in code
    assert "SAVE = RESUME_FROM or" in code
    train_cell = next(c for c in code_cells() if "model.train(" in c)
    assert 'last = f"{RUN_DIR}/weights/last.pt"' in train_cell and "YOLO(last).train(resume=True)" in train_cell
    # الوقت اللي فاضل بس: وضع الوقت بيتلغي وعدد الـ epochs بيتحسب (train_utils، متختبر لوحده)
    assert 'checkpoint["train_args"].update(time=None, epochs=epochs)' in train_cell
    assert "train_utils.resume_epochs(" in train_cell
    assert train_cell.index("if TRAINED_RUN:") < train_cell.index("if RESUME_FROM:") < train_cell.index("model.train(")
    assert '/DONE", "w")' in train_cell


def test_compares_with_the_t06_model_on_the_same_images():
    code = "\n".join(code_cells())
    assert "T06_COMMIT" in code and ':app/assets/model/money.tflite"' in code
    assert "write_predictions(T06_TFLITE, PREDICTIONS_T06)" in code
    assert "ev.write_report(clean_result, all_result, settings, Path(METRICS), baseline, intro=INTRO, extra=EXTRA)" in code


def test_runs_on_kaggle_too():
    code = "\n".join(code_cells())
    assert 'ON_KAGGLE = os.path.isdir("/kaggle/working")' in code
    assert '"/kaggle/working/ain/T10c"' in code
    assert "/content/sources" not in code and "/content/ain.vision" not in code  # كله تحت WORK
    assert "Kaggle Notebooks" in source(CELLS[0])


def test_t10c_same_data_version_when_continuing():
    """التكملة أو TRAINED_RUN على نسخة داتا تانية بتوقف (train_utils.check_same_data، متختبر لوحده)، والبصمة في التقرير."""
    data_cell = next(c for c in code_cells() if "train_utils.download_prepared(" in c)
    assert "old_runs = [Path(TRAINED_RUN).parent] if TRAINED_RUN else ([Path(SAVE)] if RESUME_FROM else [])" in data_cell
    assert 'train_utils.check_same_data(DATA_DIR / "manifest.csv", old_runs)' in data_cell
    assert 'shutil.copy(DATA_DIR / "manifest.csv", f"{SAVE}/data_manifest.csv")' in data_cell
    assert data_cell.index("check_same_data") < data_cell.index('f"{SAVE}/data_manifest.csv"')  # يقارن قبل ما يكتب
    assert "data fingerprint {DATA_ID}" in data_cell
