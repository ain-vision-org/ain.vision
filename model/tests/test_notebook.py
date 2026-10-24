"""فحص شكل model/train_colab.ipynb (من غير ما يشتغل): شرح قبل كل خلية كود، ومفيش نتايج، والمفاتيح من Secrets بس."""

from __future__ import annotations

import ast
import json
import re
from pathlib import Path

NOTEBOOK = Path(__file__).resolve().parent.parent / "train_colab.ipynb"
CELLS = json.loads(NOTEBOOK.read_text(encoding="utf-8"))["cells"]
KEY_NAMES = {"KAGGLE_API_TOKEN", "ROBOFLOW_API_KEY", "GH_TOKEN"}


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
    steps = ["get_secret(name)", "drive.mount", "git", "--list-names", "prepare_data.py {SOURCE_ARGS} --sources-csv {SOURCES_CSV}\"", ".train(", 'format="litert"',
             "ev.match_image", "ev.evaluate", "get_ipynb"]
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
    assert "egycurrency-detectron" in settings
    train_cell = next(c for c in code_cells() if "model.train(" in c)
    for arg in ("patience=PATIENCE", "time=MAX_HOURS", "**AUGMENT", "project=SAVE"):
        assert arg in train_cell, arg



def test_sources_are_two_lists_and_a_bad_source_is_skipped():
    """T10: مصادر قوية وإضافية في خلية الإعدادات، وأي مصدر فيه مشكلة بيتعدّى بسببه من غير ما يوقف الباقي."""
    settings = settings_cell()
    namespace = {}
    exec(settings.split("# Training")[0], namespace)
    strong = [name for name, _, _ in namespace["STRONG_SOURCES"]]
    assert strong == ["egycurrency", "roboflow", "banha"]  # الترتيب = مين نسخته بتفضل
    extra = dict((name, link) for name, link, _ in namespace["EXTRA_SOURCES"])
    assert extra["kaggle"] == "egyptiris/egyptian-currency" and len(extra) == 9
    assert namespace["USE_EXTRA"] is True
    names = strong + list(extra)
    assert len(set(names)) == len(names) and all(re.match(r"^[a-z][a-z0-9_]*$", n) for n in names)
    code = "\n".join(code_cells())
    assert "except Exception as error:  # one bad source must not stop the others" in code
    assert '"no version to download on Roboflow"' in code and "not boxes" in code
    assert '--source {r[\'source\']}={r[\'folder\']}" if r["level"] == "strong" else f"--extra' in code
    assert 'open(f"{SAVE}/sources.md", "w")' in code  # جدول المصادر بالرخصة


def test_resume_from_last_pt_in_the_same_drive_folder():
    """لو Colab فصل في النص: Run all بيكمّل من last.pt في نفس فولدر Drive، والتدريب اللي خلص بيتعلّم DONE."""
    code = "\n".join(code_cells())
    assert 'RUNS_ROOT = "/content", "/content/drive/MyDrive/ain/T10"' in code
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
    assert "ev.write_report(clean_result, all_result, settings, Path(METRICS), baseline)" in code


def test_runs_on_kaggle_too():
    code = "\n".join(code_cells())
    assert 'ON_KAGGLE = os.path.isdir("/kaggle/working")' in code
    assert '"/kaggle/working/ain/T10"' in code
    assert "/content/sources" not in code and "/content/ain.vision" not in code  # كله تحت WORK
    assert "Kaggle Notebooks" in source(CELLS[0])
