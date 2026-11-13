#!/usr/bin/env python3
"""توليد الجمل الصوتية المحفوظة (T08، 08-voice.md جزء 11.2).

المصدر الوحيد للجمل: app/lib/l10n/app_ar.arb (نفس الملف اللي التطبيق بيقرا منه).
الجمل اللي فيها {متغيّر} مابتتولّدش كاملة: التطبيق بيركّبها من الكلمات والأرقام (T09)،
أو بيقولها بصوت الموبايل احتياطي.

الاستخدام (من فولدر voice):
  python generate.py --check     # بيقول لو فيه جملة ناقصة أو اتغيّرت (من غير نت)
  python generate.py --samples   # 5 جمل بكذا صوت عشان صاحب المشروع يختار (محتاج مفتاح Gemini)
  python generate.py             # بيولّد الناقص بس لكل صوت في voice_config.json (محتاج مفتاح Gemini)

المفتاح: Network Secret في بيئة Claude Code (docs/ENVIRONMENT.md)، فالسكريبت عمره ما بيشوفه.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import re
import sys
import tomllib
import urllib.error
import urllib.request
import wave
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, Protocol

HERE = Path(__file__).resolve().parent
CONFIG = HERE / "voice_config.json"
SERVER_SETTINGS = HERE.parent / "server" / "settings.toml"
MANIFEST = "manifest.json"
API = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"


@dataclass(frozen=True)
class Phrase:
    key: str
    text: str

    @property
    def digest(self) -> str:
        return hashlib.sha1(self.text.encode("utf-8")).hexdigest()[:12]


def load_config(path: Path = CONFIG) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def tts_model(settings: Path = SERVER_SETTINGS) -> str:
    """اسم موديل الصوت من server/settings.toml (قرار 23)."""
    return tomllib.loads(settings.read_text(encoding="utf-8"))["gemini"]["tts"]


def load_phrases(arb: Path, skip_prefixes: list[str], skip_keys: list[str]) -> list[Phrase]:
    """الجمل الثابتة من ملف الجمل: من غير metadata، ومن غير متغيّرات، ومن غير اللي مابيتقالش."""
    data = json.loads(arb.read_text(encoding="utf-8"))
    phrases = []
    for key, value in data.items():
        if key.startswith("@") or not isinstance(value, str):
            continue
        if key in skip_keys or any(key.startswith(p) for p in skip_prefixes):
            continue
        if re.search(r"\{\w+\}", value):
            continue
        phrases.append(Phrase(key, value))
    return phrases


def voice_dir(output: Path, voice: str) -> Path:
    return output / voice.lower()


def read_manifest(folder: Path) -> dict[str, str]:
    path = folder / MANIFEST
    return json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}


def check(phrases: list[Phrase], output: Path, voices: list[str]) -> list[str]:
    """المشاكل: جملة مالهاش ملف، أو اتغيّرت بعد ما اتولّدت، أو ملف لجملة اتشالت."""
    problems = []
    keys = {p.key for p in phrases}
    for voice in voices:
        folder = voice_dir(output, voice)
        manifest = read_manifest(folder)
        for p in phrases:
            wav = folder / f"{p.key}.wav"
            if not wav.exists():
                problems.append(f"{voice}: ناقص {p.key}")
            elif manifest.get(p.key) != p.digest:
                problems.append(f"{voice}: اتغيّرت {p.key}")
        for key in sorted(set(manifest) - keys):
            problems.append(f"{voice}: زيادة {key} (الجملة اتشالت من ملف الجمل)")
    return problems


class Tts(Protocol):
    def __call__(self, text: str, voice: str) -> bytes:
        """بيرجّع PCM 16-bit mono."""


def gemini_tts(model: str, style: str, timeout: float) -> Tts:
    """خدمة الصوت من Gemini، ورا محوّل عشان نقدر نبدّلها (CLAUDE.md). المفتاح بيتحط من البيئة."""

    def speak(text: str, voice: str) -> bytes:
        body = {
            "contents": [{"parts": [{"text": f"{style}\n{text}"}]}],
            "generationConfig": {
                "responseModalities": ["AUDIO"],
                "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": voice}}},
            },
        }
        request = urllib.request.Request(
            API.format(model=model),
            data=json.dumps(body).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                result = json.loads(response.read())
        except urllib.error.HTTPError as e:
            raise RuntimeError(f"Gemini رجّع {e.code}. اتأكد إن الـ Network Secret متحط (docs/ENVIRONMENT.md).") from e
        except (urllib.error.URLError, TimeoutError) as e:
            raise RuntimeError(f"مافيش رد من Gemini خلال {timeout:.0f} ثانية: {e}") from e
        try:
            data = result["candidates"][0]["content"]["parts"][0]["inlineData"]["data"]
        except (KeyError, IndexError) as e:
            raise RuntimeError("رد Gemini مافيهوش صوت.") from e
        return base64.b64decode(data)

    return speak


def write_wav(path: Path, pcm: bytes, rate: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm)


def generate(
    phrases: list[Phrase],
    output: Path,
    voices: list[str],
    tts: Tts,
    rate: int,
    log: Callable[[str], None] = print,
) -> int:
    """بيولّد الناقص أو اللي اتغيّر بس، ويحدّث manifest.json لكل صوت. بيرجّع عدد الملفات الجديدة."""
    made = 0
    for voice in voices:
        folder = voice_dir(output, voice)
        manifest = read_manifest(folder)
        keys = {p.key for p in phrases}
        for p in phrases:
            wav = folder / f"{p.key}.wav"
            if wav.exists() and manifest.get(p.key) == p.digest:
                continue
            write_wav(wav, tts(p.text, voice), rate)
            manifest[p.key] = p.digest
            made += 1
            log(f"{voice}: {p.key}")
            (folder / MANIFEST).write_text(json.dumps(manifest, ensure_ascii=False, indent=1, sort_keys=True), encoding="utf-8")
        for stale in sorted(set(manifest) - keys):
            (folder / f"{stale}.wav").unlink(missing_ok=True)
            del manifest[stale]
        folder.mkdir(parents=True, exist_ok=True)
        (folder / MANIFEST).write_text(json.dumps(manifest, ensure_ascii=False, indent=1, sort_keys=True), encoding="utf-8")
    return made


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="بيقول لو فيه جملة ناقصة (من غير نت)")
    mode.add_argument("--samples", action="store_true", help="عينات بكذا صوت للاختيار")
    parser.add_argument("--config", type=Path, default=CONFIG)
    args = parser.parse_args(argv)

    config = load_config(args.config)
    base = args.config.resolve().parent
    arb = (base / config["arb"]).resolve()
    output = (base / config["output"]).resolve()
    phrases = load_phrases(arb, config["skip_prefixes"], config["skip_keys"])

    if args.check:
        problems = check(phrases, output, config["voices"])
        for p in problems:
            print(p)
        if problems:
            print(f"✗ {len(problems)} مشكلة. شغّل: python generate.py")
            return 1
        print(f"✓ كل الجمل موجودة ({len(phrases)} جملة × {len(config['voices'])} صوت).")
        return 0

    tts = gemini_tts(tts_model(), config["style"], config["timeout_seconds"])
    try:
        if args.samples:
            by_key = {p.key: p for p in phrases}
            samples = [by_key[k] for k in config["sample_keys"]]
            out = base / "samples"
            made = generate(samples, out, config["sample_voices"], tts, config["sample_rate"])
            print(f"✓ {made} عينة في {out}")
            return 0
        made = generate(phrases, output, config["voices"], tts, config["sample_rate"])
    except RuntimeError as e:
        print(f"✗ {e}", file=sys.stderr)
        return 2
    print(f"✓ اتولّد {made} ملف.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
