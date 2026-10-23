#!/usr/bin/env python3
"""فحوصات هيكل المستودع (T01): الفولدرات، والأسرار، و.gitignore، وأدوات Claude Code.

الاستخدام: python3 scripts/check_repo.py [--root PATH]
بيطبع كل مشكلة، وبيخرج بـ 1 لو فيه مشاكل.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

FOLDERS = ["app", "server", "model", "voice"]

REQUIRED_FILES = [
    ".flutter-version",
    "server/.env.example",
    ".claude/settings.json",
    ".claude/hooks/session-start.sh",
    ".claude/commands/task.md",
    ".claude/agents/reviewer.md",
]

# مسارات لازم .gitignore يتجاهلها (مش لازم تكون موجودة).
MUST_IGNORE = [
    "data/sample.jpg",
    "model/data/sample.jpg",
    "models/best.pt",
    "model/models/best.pt",
    ".env",
    "server/.env",
    "server/prod.env",
    "model/runs/train/weights/best.pt",
    "weights.pt",
    "app/build/app.apk",
    "app/.dart_tool/package_config.json",
    "build/output.txt",
]

# فولدرات كود عادية لازم تترفع حتى لو اسمها data أو models.
MUST_NOT_IGNORE = [
    "server/.env.example",
    "app/assets/model/money.tflite",
    "app/lib/data/repository.dart",
    "app/lib/models/note.dart",
]

# فولدرات الداتا والأوزان: ممنوع يتتبّع منها أي حاجة.
DATA_DIRS = ("data/", "model/data/", "models/", "model/models/")

SECRET_PATTERNS = {
    "مفتاح جوجل": re.compile(r"AIza[0-9A-Za-z_\-]{35}"),
    "مفتاح OpenAI/Anthropic": re.compile(r"\bsk-[A-Za-z0-9_\-]{20,}"),
    "توكن GitHub": re.compile(r"\b(ghp|gho|ghs|ghu|github_pat)_[A-Za-z0-9_]{20,}"),
    "مفتاح خاص": re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    "مفتاح AWS": re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
}

ENV_NAME = re.compile(r"^[A-Z][A-Z0-9_]*=$")
VERSION = re.compile(r"^\d+\.\d+\.\d+$")


def git(root: Path, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", *args], cwd=root, capture_output=True, text=True)


def tracked_files(root: Path) -> list[str]:
    out = git(root, "ls-files", "-z")
    if out.returncode != 0:
        raise SystemExit(f"مش مستودع git: {root}")
    return [f for f in out.stdout.split("\0") if f]


def is_ignored(root: Path, path: str) -> bool:
    return git(root, "check-ignore", "-q", "--no-index", path).returncode == 0


def check_structure(root: Path) -> list[str]:
    problems = []
    for folder in FOLDERS:
        if not (root / folder / "README.md").is_file():
            problems.append(f"ناقص {folder}/README.md")
    for path in REQUIRED_FILES:
        if not (root / path).is_file():
            problems.append(f"ناقص {path}")
    version_file = root / ".flutter-version"
    if version_file.is_file() and not VERSION.match(version_file.read_text().strip()):
        problems.append(".flutter-version لازم يبقى فيه نسخة بشكل X.Y.Z بس")
    return problems


def check_tracked(files: list[str]) -> list[str]:
    problems = []
    for f in files:
        name = Path(f).name
        is_env = name.endswith(".env") or name.startswith(".env.")
        if is_env and name != ".env.example":
            problems.append(f"ملف أسرار متتبّع في git: {f}")
        if f.startswith(DATA_DIRS):
            problems.append(f"داتا متتبّعة في git: {f}")
        if f.endswith((".pt", ".pth")):
            problems.append(f"أوزان تدريب متتبّعة في git: {f}")
    return problems


def check_env_example(root: Path) -> list[str]:
    path = root / "server/.env.example"
    if not path.is_file():
        return []
    problems = []
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if not ENV_NAME.match(line):
            problems.append(f"server/.env.example سطر {n}: لازم اسم بس من غير قيمة (NAME=)")
    return problems


def check_secrets(root: Path, files: list[str]) -> list[str]:
    problems = []
    for f in files:
        path = root / f
        if not path.is_file():
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue  # ملفات binary
        for label, pattern in SECRET_PATTERNS.items():
            for match in pattern.finditer(text):
                line = text.count("\n", 0, match.start()) + 1
                problems.append(f"شكل {label} في {f} سطر {line}")
    return problems


def check_gitignore(root: Path) -> list[str]:
    problems = []
    for path in MUST_IGNORE:
        if not is_ignored(root, path):
            problems.append(f".gitignore مش بيتجاهل {path}")
    for path in MUST_NOT_IGNORE:
        if is_ignored(root, path):
            problems.append(f".gitignore بيتجاهل {path} وده لازم يترفع")
    return problems


def run_checks(root: Path) -> list[str]:
    files = tracked_files(root)
    return (
        check_structure(root)
        + check_tracked(files)
        + check_env_example(root)
        + check_secrets(root, files)
        + check_gitignore(root)
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent)
    root = parser.parse_args().root.resolve()
    problems = run_checks(root)
    for p in problems:
        print(f"✗ {p}")
    if problems:
        print(f"\n{len(problems)} مشكلة.")
        return 1
    print("✓ فحوصات المستودع كلها تمام.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
