"""قراية ملف الإعدادات settings.toml (أسامي موديلات Gemini، قرار 23)."""

from __future__ import annotations

import tomllib
from dataclasses import dataclass
from pathlib import Path

SETTINGS_PATH = Path(__file__).with_name("settings.toml")


class ConfigError(Exception):
    """ملف الإعدادات ناقص أو فيه غلط."""


@dataclass(frozen=True)
class GeminiModels:
    understand: str
    money_review: str
    transcribe: str
    tts: str


@dataclass(frozen=True)
class Settings:
    gemini: GeminiModels


def load_settings(path: Path = SETTINGS_PATH) -> Settings:
    try:
        data = tomllib.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as e:
        raise ConfigError(f"ملف الإعدادات مش موجود: {path}") from e
    except tomllib.TOMLDecodeError as e:
        raise ConfigError(f"ملف الإعدادات مش مكتوب صح: {path}: {e}") from e

    section = data.get("gemini")
    if not isinstance(section, dict):
        raise ConfigError(f"ناقص قسم [gemini] في {path}")

    models = {}
    for role in GeminiModels.__dataclass_fields__:
        value = section.get(role)
        if not isinstance(value, str) or not value.strip():
            raise ConfigError(f"ناقص اسم موديل Gemini لـ «{role}» في {path}")
        models[role] = value.strip()
    return Settings(gemini=GeminiModels(**models))
