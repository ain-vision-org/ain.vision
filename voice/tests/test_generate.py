"""T08: اختبارات توليد الجمل من غير نت (خدمة صوت وهمية)."""

from __future__ import annotations

import json
import sys
import wave
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import generate  # noqa: E402

ARB = {
    "@@locale": "ar",
    "appTitle": "عين",
    "@appTitle": {"description": "x"},
    "money50": "دي خمسين جنيه",
    "@money50": {"description": "x"},
    "moneyScene": "قدامك {bills}، مجموعهم {total} جنيه",
    "diagModel": "الموديل",
    "reminderTaken": "خدته",
}


def write_arb(tmp: Path, data: dict) -> Path:
    path = tmp / "app_ar.arb"
    path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    return path


def fake_tts(calls: list):
    def speak(text: str, voice: str) -> bytes:
        calls.append((text, voice))
        return b"\x00\x01" * 100

    return speak


def phrases(tmp: Path, data: dict = ARB):
    return generate.load_phrases(write_arb(tmp, data), ["diag"], ["appTitle"])


def test_phrases_skip_metadata_placeholders_and_screen_only(tmp_path):
    keys = [p.key for p in phrases(tmp_path)]
    assert keys == ["money50", "reminderTaken"]


def test_check_reports_missing_then_ok_after_generate(tmp_path):
    ps = phrases(tmp_path)
    out = tmp_path / "out"
    assert len(generate.check(ps, out, ["Kore", "Puck"])) == 4
    calls = []
    made = generate.generate(ps, out, ["Kore", "Puck"], fake_tts(calls), 24000, log=lambda _: None)
    assert made == 4
    assert generate.check(ps, out, ["Kore", "Puck"]) == []
    with wave.open(str(out / "kore" / "money50.wav")) as w:
        assert (w.getnchannels(), w.getsampwidth(), w.getframerate()) == (1, 2, 24000)


def test_only_missing_or_changed_are_regenerated(tmp_path):
    out = tmp_path / "out"
    calls = []
    generate.generate(phrases(tmp_path), out, ["Kore"], fake_tts(calls), 24000, log=lambda _: None)
    calls.clear()
    changed = dict(ARB, money50="دي خمسين جنيه مصري")
    ps = phrases(tmp_path, changed)
    assert generate.check(ps, out, ["Kore"]) == ["Kore: اتغيّرت money50"]
    generate.generate(ps, out, ["Kore"], fake_tts(calls), 24000, log=lambda _: None)
    assert calls == [("دي خمسين جنيه مصري", "Kore")]


def test_removed_phrase_is_reported_and_cleaned(tmp_path):
    out = tmp_path / "out"
    generate.generate(phrases(tmp_path), out, ["Kore"], fake_tts([]), 24000, log=lambda _: None)
    smaller = {k: v for k, v in ARB.items() if k != "reminderTaken"}
    ps = phrases(tmp_path, smaller)
    assert any("زيادة reminderTaken" in p for p in generate.check(ps, out, ["Kore"]))
    generate.generate(ps, out, ["Kore"], fake_tts([]), 24000, log=lambda _: None)
    assert not (out / "kore" / "reminderTaken.wav").exists()
    assert generate.check(ps, out, ["Kore"]) == []


def test_real_files_are_consistent():
    """ملف الإعدادات الحقيقي، وملف الجمل الحقيقي، واسم موديل الصوت من server/settings.toml."""
    config = generate.load_config()
    arb = (generate.HERE / config["arb"]).resolve()
    ps = generate.load_phrases(arb, config["skip_prefixes"], config["skip_keys"])
    keys = {p.key for p in ps}
    assert len(ps) > 20
    assert set(config["sample_keys"]) <= keys
    assert set(config["voices"]) <= set(config["sample_voices"])
    assert generate.tts_model().endswith("tts")


def test_check_command_exit_code(tmp_path, capsys):
    config = generate.load_config()
    arb = write_arb(tmp_path, ARB)
    custom = dict(config, arb=str(arb), output=str(tmp_path / "out"), voices=["Kore"])
    path = tmp_path / "voice_config.json"
    path.write_text(json.dumps(custom, ensure_ascii=False), encoding="utf-8")
    assert generate.main(["--check", "--config", str(path)]) == 1
    generate.generate(phrases(tmp_path), tmp_path / "out", ["Kore"], fake_tts([]), 24000, log=lambda _: None)
    assert generate.main(["--check", "--config", str(path)]) == 0
    assert "✓" in capsys.readouterr().out


def test_no_key_in_code():
    code = (generate.HERE / "generate.py").read_text(encoding="utf-8")
    assert "AIza" not in code and "key=" not in code
