"""اختبارات .claude/hooks/session-start.sh من غير نت (Flutter وهمي)."""

import os
import subprocess
from pathlib import Path

from conftest import REPO

HOOK = REPO / ".claude/hooks/session-start.sh"
VERSION = (REPO / ".flutter-version").read_text().strip()
BASE_PATH = "/usr/bin:/bin"


def run_hook(home: Path, **env: str) -> subprocess.CompletedProcess:
    full_env = {"HOME": str(home), "PATH": BASE_PATH, "CLAUDE_PROJECT_DIR": str(REPO), **env}
    return subprocess.run(
        ["bash", str(HOOK)], env=full_env, capture_output=True, text=True, timeout=60
    )


def fake_flutter(bin_dir: Path, version: str) -> Path:
    """flutter وهمي بيرد على --version و--version --machine و config."""
    bin_dir.mkdir(parents=True)
    script = bin_dir / "flutter"
    script.write_text(
        "#!/usr/bin/env bash\n"
        'if [[ "$*" == "--version --machine" ]]; then\n'
        f'  echo \'{{"frameworkVersion":"{version}","channel":"stable"}}\'\n'
        'elif [[ "$1" == "--version" ]]; then\n'
        f'  echo "Flutter {version} • fake"\n'
        "fi\n"
    )
    script.chmod(0o755)
    return script


def test_flutter_not_on_path():
    # الاختبار نفسه محتاج إن /usr/bin مافيهوش flutter.
    assert not any(Path(d, "flutter").exists() for d in BASE_PATH.split(":"))


def test_personal_machine_without_flutter_downloads_nothing(tmp_path):
    home = tmp_path / "home"
    home.mkdir()
    result = run_hook(home)  # من غير CLAUDE_CODE_REMOTE
    assert result.returncode == 0
    assert "Flutter مش متسطّب" in result.stdout
    assert "الجلسة السحابية بس" in result.stdout
    assert list(home.iterdir()) == []  # مانزّلش حاجة


def test_personal_machine_false_flag_downloads_nothing(tmp_path):
    home = tmp_path / "home"
    home.mkdir()
    result = run_hook(home, CLAUDE_CODE_REMOTE="false")
    assert result.returncode == 0
    assert "Flutter مش متسطّب" in result.stdout
    assert list(home.iterdir()) == []


def test_personal_machine_with_other_version_warns(tmp_path):
    home = tmp_path / "home"
    home.mkdir()
    bin_dir = tmp_path / "other"
    fake_flutter(bin_dir, "1.0.0")
    result = run_hook(home, PATH=f"{bin_dir}:{BASE_PATH}")
    assert result.returncode == 0
    assert "نسخته مش" in result.stdout
    assert list(home.iterdir()) == []


def test_installed_flutter_prints_version_and_sets_path(tmp_path):
    home = tmp_path / "home"
    fake_flutter(home / "flutter/bin", VERSION)
    env_file = tmp_path / "env"
    result = run_hook(home, CLAUDE_CODE_REMOTE="true", CLAUDE_ENV_FILE=str(env_file))
    assert result.returncode == 0
    assert f"Flutter {VERSION} • fake" in result.stdout
    assert str(home / "flutter/bin") in env_file.read_text()


def test_flutter_on_path_with_right_version_is_used(tmp_path):
    home = tmp_path / "home"
    home.mkdir()
    bin_dir = tmp_path / "opt/bin"
    fake_flutter(bin_dir, VERSION)
    result = run_hook(home, PATH=f"{bin_dir}:{BASE_PATH}")
    assert result.returncode == 0
    assert f"Flutter {VERSION} • fake" in result.stdout
    assert list(home.iterdir()) == []


def test_cloud_does_not_delete_non_flutter_folder(tmp_path):
    home = tmp_path / "home"
    keep = home / "flutter/keep.txt"
    keep.parent.mkdir(parents=True)
    keep.write_text("mine")
    result = run_hook(home, CLAUDE_CODE_REMOTE="true")
    assert result.returncode == 0
    assert keep.read_text() == "mine"
    assert "مش همسحه" in result.stdout


def test_hook_is_executable():
    assert os.access(HOOK, os.X_OK)
