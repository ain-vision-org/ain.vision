"""فحص شكل model/prepare_colab.ipynb (T10b) من غير ما يشتغل: الخطوات بالعربي، والمفاتيح من Secrets بس،
والترتيب، والخصوصية (من غير EXIF، وKaggle خاص)، والفكة مابتدخلش التدريب، والاختبار الناقص مابيوقفش."""

from __future__ import annotations

import ast
import json
import re
from pathlib import Path

NOTEBOOK = Path(__file__).resolve().parent.parent / "prepare_colab.ipynb"
CELLS = json.loads(NOTEBOOK.read_text(encoding="utf-8"))["cells"]
KEY_NAMES = {"KAGGLE_API_TOKEN", "ROBOFLOW_API_KEY", "GH_TOKEN"}


def source(cell) -> str:
    s = cell["source"]
    return s if isinstance(s, str) else "".join(s)


def code_cells():
    return [source(c) for c in CELLS if c["cell_type"] == "code"]


CODE = "\n".join(code_cells())


def cell_with(text: str) -> str:
    return next(c for c in code_cells() if text in c)


def test_first_cell_is_arabic_steps():
    first = source(CELLS[0])
    assert CELLS[0]["cell_type"] == "markdown" and "خطوات التشغيل" in first
    for name in KEY_NAMES:
        assert f"`{name}`" in first
    for words in ("`ain-money`", "`ain-money-data`", "Private", "test - اختبار", "الاختبار ناقص", "KAGGLE_USER",
                  "Save a copy in Drive",
                  "Create New Version", "Auto-Orient", "CONTINUE_WITHOUT_REVIEW", "GPS"):
        assert words in first, words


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
    assert "get_secret = userdata.get" in CODE and "get_secret(name)" in CODE
    assert set(re.findall(r'"([A-Z_]+)"', CODE.split("KEY_NAMES = ")[1].split("\n")[0])) == KEY_NAMES
    assert not re.search(r"(api_key|KEY|TOKEN)\s*=\s*\"[^\"]+\"", CODE)  # مفيش مفتاح مكتوب


def test_code_cells_are_valid_python():
    for text in code_cells():
        python = "\n".join("pass" if line.lstrip().startswith("!") else line for line in text.split("\n"))
        ast.parse(python)


def test_settings():
    namespace = {}
    exec(code_cells()[0], namespace)
    assert namespace["ROBOFLOW_PROJECT"] == "ain-money" and namespace["ROBOFLOW_WORKSPACE"]
    assert namespace["KAGGLE_DATASET"] == "ain-money-data"
    assert re.fullmatch(r"[a-z0-9][a-z0-9-]*", namespace["KAGGLE_USER"])  # اسم مستخدم Kaggle (مش سر)
    assert namespace["PHOTOS_FOLDER"] == "تصوير الفلوس" and namespace["CONTINUE_WITHOUT_REVIEW"] is False
    # المصادر الجاهزة (T10a): بقت هنا بس من T10c (نوت بوك التدريب بياخد الداتا جاهزة من Kaggle)
    assert [name for name, _, _ in namespace["STRONG_SOURCES"]] == ["egycurrency", "roboflow", "banha"]
    extra = dict((name, link) for name, link, _ in namespace["EXTRA_SOURCES"])
    assert extra["kaggle"] == "egyptiris/egyptian-currency" and len(extra) == 9


def test_steps_in_order():
    steps = ["get_secret(name)", "drive.mount", "git", "ours.scan_drive(", "ours.save_jpeg(", "ours.decide(",
             "project.upload(", "Pause 3", "ours.write_yolo(", "--list-names", "Pause 2",
             "ours.test_coverage(", '"datasets", "create"']
    positions = [CODE.index(s) for s in steps]
    assert positions == sorted(positions)


def test_photos_saved_without_exif_only():
    """كل صورة طالعة بتتحفظ بـ save_jpeg (من غير EXIF)، مفيش .save( تاني على صورنا."""
    convert = cell_with("ours.save_jpeg(")
    assert ".save(" not in convert.replace("ours.save_jpeg(", "")
    assert "ours.normalize_image(" in convert and "ours.iter_video_frames(" in convert and "ours.select_frames(" in convert
    assert "except Exception as error:  # one bad file must not stop the others" in convert


def test_prelabel_one_box_per_note():
    cell = cell_with("ours.decide(")
    assert "agnostic_nms=True" in cell and 'task="detect"' in cell
    assert 'app/assets/model/money.tflite' in cell


def test_roboflow_upload_is_not_repeated_and_coins_never_train():
    upload = cell_with("project.upload(")
    assert "ours.read_registry(REGISTRY)" in upload and "ours.add_to_registry(REGISTRY" in upload
    assert '"t10b-test"' in upload and '"t10b-review"' in upload and '"t10b-coins"' in upload
    assert 'REGISTRY = f"{SAVE}/roboflow_uploaded.csv"' in CODE
    pause = cell_with("Pause 3")
    assert "ours.remove_tokens(Path(REVIEWED_DIR), ours.COINS_WORD" in pause
    assert pause.index("remove_tokens") < pause.index("reviewed_stems")
    assert "if waiting and not CONTINUE_WITHOUT_REVIEW:" in pause
    # الصور الواضحة: من غير الفكة (deferred) ومن غير اللي اتراجعت (عشان ماتتعدّش مرتين)
    auto = cell_with("ours.write_yolo(")
    assert 'r["status"] == ours.AUTO and r["stem"].lower() not in reviewed' in auto


def test_test_folder_missing_does_not_stop():
    cell = cell_with("ours.test_coverage(")
    assert "raise" not in cell
    assert "The test is not complete yet" in cell
    assert 'open(f"{SAVE}/ours_summary.md", "w")' in cell


def test_kaggle_upload_is_a_few_parts_not_thousands_of_files():
    """T10c: --dir-mode zip خلّى Kaggle يفكّ الداتا 32 ألف ملف ومايعرفش يرجّعها (404). دلوقتي: أجزاء .bin
    + ملفات صغيرة في فولدر رفع من غير فولدرات جواه (ain_data/kaggle_pack.py، متختبر لوحده)."""
    cell = cell_with('"datasets", "create"')
    assert "kaggle_pack.pack_for_kaggle(Path(DATA_DIR), UPLOAD_DIR)" in cell
    assert "--dir-mode" not in cell
    assert '"-p", str(UPLOAD_DIR)' in cell and cell.count('"-p", str(UPLOAD_DIR)') == 2
    assert 'UPLOAD_DIR / "dataset-metadata.json"' in cell
    assert "ain-data-000.bin" in source(CELLS[0])
    # Kaggle ممكن يفك الأجزاء تاني: بنتأكد هنا (مش في التدريب) إن أساميها موجودة بعد ما الحالة تبقى ready
    assert cell.index('"datasets", "create"') < cell.index('"datasets", "files", DATASET_ID')
    assert "kaggle_pack.missing_on_kaggle(listing, packed)" in cell and 'if status == "ready":' in cell
    assert "time.sleep(30)" in cell and "range(60)" in cell  # مستني لحد 30 دقيقة، مش للأبد


def test_kaggle_dataset_is_private():
    cell = cell_with('"datasets", "create"')
    assert "\"--public\"" not in CODE  # مش متباصي كـ argument (مكتوب في تعليق بس)
    assert '"datasets", "version"' in cell and '"datasets", "status"' in cell
    assert '"id": DATASET_ID' in cell and "Do not make it public" in cell


def test_all_reports_go_to_drive():
    for name in ("sources.md", "data_report.md", "ours_summary.md"):
        assert f'{{SAVE}}/{name}' in CODE, name
    assert 'SAVE = "/content/drive/MyDrive/ain/T10b"' in CODE


def test_reviewer_fixes_t10b():
    """تاريخ مش مضمون مابيشيلش صور، والفيديو اللي مطلعش منه حاجة بيتقال، والمستني مراجعة بيتحفظ، والرفع الطويل ليه مهلة."""
    convert = cell_with("ours.save_jpeg(")
    assert "ours.video_creation_date(m.path)" in convert and "EMPTY_VIDEOS.append(m.rel)" in convert
    assert "round(t * 10)" in convert  # رقم الفريم = الثانية × 10، مش ترتيبه
    assert "phone" not in convert  # مفيش اسم موبايل في الاسم
    assert 'f"{SAVE}/waiting_review.csv"' in cell_with("Pause 3")
    assert "Mark Null" in source(CELLS[0]) and "امسحها من Drive" in source(CELLS[0])
    assert "except subprocess.TimeoutExpired:" in cell_with("def run(")
    assert "timeout=3 * 3600" in cell_with('"datasets", "create"')
    summary = cell_with("ours.test_coverage(")
    assert '"test_day"' in summary and "EMPTY_VIDEOS" in summary


def test_reviewed_photos_from_one_class_folder_take_the_folder_class():
    """الـ Auto Label على Roboflow بيخلط القيمة: صور فولدر عملة واحدة بتاخد فئة الفولدر، بعد شيل الفكة وقبل العدّ."""
    pause = cell_with("Pause 3")
    assert pause.index("ours.remove_tokens(") < pause.index("ours.force_folder_class(") < pause.index("ours.reviewed_stems(")
    assert "FOLDER_OF = ours.single_folder_of(RECORDS, IDS, OCFG.review_always)" in pause  # متختبرة في test_ours
    assert "FORCED.null" in pause and "FORCED.null" in cell_with("ours.test_coverage(")  # صور فولدر عملة من غير مربع
    assert "FORCED.many_boxes" in pause  # أسامي الصور اللي فيها أكتر من مربع بتتطبع
    assert "FORCED.many_boxes" in cell_with("ours.test_coverage(")  # وبتتكتب في ours_summary.md
