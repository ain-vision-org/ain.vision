"""فحص شكل model/train_colab.ipynb (من غير ما يشتغل): شرح قبل كل خلية كود، ومفيش نتايج، والمفاتيح من Colab Secrets بس."""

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
    assert "userdata.get(name)" in code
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
    steps = ["userdata.get", "drive.mount", "git", "--list-names", "prepare_data.py {SOURCES}\"", ".train(", 'format="litert"',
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
