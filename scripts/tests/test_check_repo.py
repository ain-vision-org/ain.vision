"""اختبارات scripts/check_repo.py على مستودع git وهمي مؤقت."""

import shutil
import subprocess
from pathlib import Path

import pytest

import check_repo
from conftest import REPO

# المفاتيح الوهمية بتتركّب هنا عشان الفحص مايمسكش ملف الاختبار نفسه.
FAKE_GOOGLE_KEY = "AIza" + "x" * 35
FAKE_PRIVATE_KEY = "-----BEGIN " + "RSA PRIVATE KEY-----"


def git(root: Path, *args: str) -> None:
    subprocess.run(["git", *args], cwd=root, check=True, capture_output=True)


@pytest.fixture
def repo(tmp_path: Path) -> Path:
    """نسخة من الملفات المطلوبة في مستودع git جديد."""
    git(tmp_path, "init", "-q")
    for path in ["README.md", ".gitignore", *check_repo.REQUIRED_FILES]:
        dest = tmp_path / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(REPO / path, dest)
    for folder in check_repo.FOLDERS:
        (tmp_path / folder).mkdir(exist_ok=True)
        shutil.copy(REPO / folder / "README.md", tmp_path / folder / "README.md")
    git(tmp_path, "add", "-A")
    return tmp_path


def force_add(root: Path, path: str, content: str = "x\n") -> None:
    dest = root / path
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(content)
    git(root, "add", "-f", path)


def test_real_repo_passes():
    assert check_repo.run_checks(REPO) == []


def test_clean_copy_passes(repo):
    assert check_repo.run_checks(repo) == []


@pytest.mark.parametrize("path", [".env", "server/.env", "server/prod.env", "server/.env.local"])
def test_tracked_env_file_fails(repo, path):
    force_add(repo, path, "GEMINI_API_KEY=abc\n")
    assert any(path in p for p in check_repo.run_checks(repo))


@pytest.mark.parametrize(
    "path",
    ["data/img.jpg", "model/data/img.jpg", "models/w.bin", "model/models/w.bin", "model/runs/best.pt"],
)
def test_tracked_data_or_weights_fail(repo, path):
    force_add(repo, path)
    assert any(path in p for p in check_repo.run_checks(repo))


def test_env_example_with_value_fails(repo):
    (repo / "server/.env.example").write_text("GEMINI_API_KEY=real-value\n")
    problems = check_repo.run_checks(repo)
    assert any(".env.example" in p for p in problems)


@pytest.mark.parametrize("secret", [FAKE_GOOGLE_KEY, FAKE_PRIVATE_KEY, "ghp_" + "a" * 36])
def test_secret_in_tracked_file_fails(repo, secret):
    force_add(repo, "app/config.txt", f"key = {secret}\n")
    assert any("app/config.txt" in p for p in check_repo.run_checks(repo))


def test_secret_in_untracked_file_is_ignored(repo):
    (repo / "notes.txt").write_text(FAKE_GOOGLE_KEY)
    assert check_repo.run_checks(repo) == []


@pytest.mark.parametrize("path", check_repo.REQUIRED_FILES + ["voice/README.md"])
def test_missing_file_fails(repo, path):
    (repo / path).unlink()
    assert any(path in p for p in check_repo.run_checks(repo))


def test_bad_flutter_version_fails(repo):
    (repo / ".flutter-version").write_text("stable\n")
    assert any(".flutter-version" in p for p in check_repo.run_checks(repo))


def test_weak_gitignore_fails(repo):
    (repo / ".gitignore").write_text("data/\n")
    problems = check_repo.run_checks(repo)
    assert any(".env" in p for p in problems)
    assert any("model/runs" in p for p in problems)


@pytest.mark.parametrize("path", ["app/lib/data/repository.dart", "app/lib/models/note.dart"])
def test_code_folders_named_data_or_models_are_allowed(repo, path):
    dest = repo / path
    dest.parent.mkdir(parents=True)
    dest.write_text("class X {}\n")
    git(repo, "add", path)  # من غير -f: لازم مايكونش متجاهل
    assert path in subprocess.run(
        ["git", "ls-files"], cwd=repo, capture_output=True, text=True
    ).stdout
    assert check_repo.run_checks(repo) == []


def test_old_unanchored_patterns_fail(repo):
    with (repo / ".gitignore").open("a") as f:
        f.write("data/\nmodels/\n")
    problems = check_repo.run_checks(repo)
    assert any("app/lib/data" in p for p in problems)
    assert any("app/lib/models" in p for p in problems)


@pytest.mark.parametrize(
    ("path", "ignored"),
    [
        ("app/lib/data/x.dart", False),
        ("app/lib/models/x.dart", False),
        ("data/x.jpg", True),
        ("model/data/x.jpg", True),
        ("models/x.bin", True),
        ("model/models/x.bin", True),
    ],
)
def test_real_gitignore(path, ignored):
    assert check_repo.is_ignored(REPO, path) is ignored
