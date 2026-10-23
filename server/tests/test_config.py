import re
from dataclasses import fields
from pathlib import Path

import pytest

from config import SETTINGS_PATH, ConfigError, GeminiModels, load_settings

SERVER_DIR = Path(__file__).resolve().parents[1]


def write(tmp_path: Path, text: str) -> Path:
    path = tmp_path / "settings.toml"
    path.write_text(text, encoding="utf-8")
    return path


def test_real_settings_have_every_model():
    gemini = load_settings().gemini
    for field in fields(GeminiModels):
        name = getattr(gemini, field.name)
        assert name.startswith("gemini-"), field.name


def test_missing_file(tmp_path):
    with pytest.raises(ConfigError, match="مش موجود"):
        load_settings(tmp_path / "nope.toml")


def test_bad_toml(tmp_path):
    with pytest.raises(ConfigError, match="مش مكتوب صح"):
        load_settings(write(tmp_path, "[gemini\n"))


def test_missing_section(tmp_path):
    with pytest.raises(ConfigError, match=r"\[gemini\]"):
        load_settings(write(tmp_path, "[other]\nx = 1\n"))


@pytest.mark.parametrize("role", [f.name for f in fields(GeminiModels)])
def test_missing_or_empty_model(tmp_path, role):
    lines = [f'{f.name} = "gemini-x"' for f in fields(GeminiModels) if f.name != role]
    with pytest.raises(ConfigError, match=role):
        load_settings(write(tmp_path, "[gemini]\n" + "\n".join(lines) + "\n"))
    with pytest.raises(ConfigError, match=role):
        load_settings(write(tmp_path, "[gemini]\n" + "\n".join(lines) + f'\n{role} = "  "\n'))


def test_no_model_names_in_code():
    # قرار 23: أسامي الموديلات في settings.toml بس.
    pattern = re.compile(r"[\"']gemini-[\w.\-]+[\"']")
    offenders = [
        str(p.relative_to(SERVER_DIR))
        for p in SERVER_DIR.rglob("*.py")
        if "tests" not in p.parts and pattern.search(p.read_text(encoding="utf-8"))
    ]
    assert offenders == []


def test_settings_file_has_no_secrets():
    text = SETTINGS_PATH.read_text(encoding="utf-8")
    assert not re.search(r"AIza[0-9A-Za-z_\-]{35}", text)
    assert "key" not in text.lower().replace("مفتاح", "")
