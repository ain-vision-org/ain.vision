#!/usr/bin/env python3
"""فحص الـ APK بعد البناء (T03): الأذونات في الـ manifest النهائي، وبصمة التوقيع.

الأذونات بتتقرا من جوه الـ APK (بعد دمج كل المكتبات) بـ aapt2، والبصمة بـ apksigner.
- يفشل لو فيه إذن حساس مش في scripts/apk_permissions.json، أو لو إذن مطلوب (CAMERA) ناقص.
- يفشل لو بصمة SHA-1 مش هي اللي في app/android/keystores/debug.sha1.

الاستخدام: python3 scripts/check_apk.py path/to/app.apk
(محتاج ANDROID_HOME فيه build-tools، أو --aapt2 و--apksigner.)
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PERMISSIONS_FILE = ROOT / "scripts/apk_permissions.json"
SHA1_FILE = ROOT / "app/android/keystores/debug.sha1"

# أذونات أندرويد الحساسة: الـ runtime (dangerous) والخاصة (special). من developer.android.com.
SENSITIVE = {
    "android.permission.ACCEPT_HANDOVER",
    "android.permission.ACCESS_BACKGROUND_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_MEDIA_LOCATION",
    "android.permission.ACTIVITY_RECOGNITION",
    "com.android.voicemail.permission.ADD_VOICEMAIL",
    "android.permission.ANSWER_PHONE_CALLS",
    "android.permission.BLUETOOTH_ADVERTISE",
    "android.permission.BLUETOOTH_CONNECT",
    "android.permission.BLUETOOTH_SCAN",
    "android.permission.BODY_SENSORS",
    "android.permission.BODY_SENSORS_BACKGROUND",
    "android.permission.CALL_PHONE",
    "android.permission.CAMERA",
    "android.permission.GET_ACCOUNTS",
    "android.permission.MANAGE_EXTERNAL_STORAGE",
    "android.permission.NEARBY_WIFI_DEVICES",
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.PROCESS_OUTGOING_CALLS",
    "android.permission.READ_CALENDAR",
    "android.permission.READ_CALL_LOG",
    "android.permission.READ_CONTACTS",
    "android.permission.READ_EXTERNAL_STORAGE",
    "android.permission.READ_MEDIA_AUDIO",
    "android.permission.READ_MEDIA_IMAGES",
    "android.permission.READ_MEDIA_VIDEO",
    "android.permission.READ_MEDIA_VISUAL_USER_SELECTED",
    "android.permission.READ_PHONE_NUMBERS",
    "android.permission.READ_PHONE_STATE",
    "android.permission.READ_SMS",
    "android.permission.RECEIVE_MMS",
    "android.permission.RECEIVE_SMS",
    "android.permission.RECEIVE_WAP_PUSH",
    "android.permission.RECORD_AUDIO",
    "android.permission.SEND_SMS",
    "android.permission.USE_SIP",
    "android.permission.UWB_RANGING",
    "android.permission.WRITE_CALENDAR",
    "android.permission.WRITE_CALL_LOG",
    "android.permission.WRITE_CONTACTS",
    "android.permission.WRITE_EXTERNAL_STORAGE",
    # خاصة (بتتفتح من الإعدادات)
    "android.permission.REQUEST_INSTALL_PACKAGES",
    "android.permission.SCHEDULE_EXACT_ALARM",
    "android.permission.USE_EXACT_ALARM",
    "android.permission.SYSTEM_ALERT_WINDOW",
    "android.permission.WRITE_SETTINGS",
    "android.permission.USE_FULL_SCREEN_INTENT",
    "android.permission.BIND_ACCESSIBILITY_SERVICE",
    "android.permission.PACKAGE_USAGE_STATS",
    "android.permission.QUERY_ALL_PACKAGES",
    "android.permission.ACCESS_NOTIFICATION_POLICY",
    # خدمات في الخلفية بتستخدم الكاميرا أو المايك أو الموقع
    "android.permission.FOREGROUND_SERVICE_CAMERA",
    "android.permission.FOREGROUND_SERVICE_MICROPHONE",
    "android.permission.FOREGROUND_SERVICE_LOCATION",
}

USES_PERMISSION = re.compile(r"^uses-permission(?:-sdk-23)?: name='([^']+)'", re.MULTILINE)
SHA1_LINE = re.compile(r"certificate SHA-1 digest: ([0-9a-fA-F]{40})")
TASK_ID = re.compile(r"^T\d{2}$")


def load_policy(path: Path = PERMISSIONS_FILE) -> tuple[dict[str, str], list[str]]:
    data = json.loads(path.read_text(encoding="utf-8"))
    return data["allowed"], data["required"]


def check_policy(allowed: dict[str, str], required: list[str]) -> list[str]:
    """ملف القايمة نفسه سليم: كل إذن جنبه رقم تاسك، والمطلوب موجود في المسموح."""
    problems = [
        f"apk_permissions.json: {name} لازم جنبه رقم تاسك زي T02 (لقيت {task!r})"
        for name, task in allowed.items()
        if not (isinstance(task, str) and TASK_ID.match(task))
    ]
    problems += [
        f"apk_permissions.json: {name} مطلوب بس مش في المسموح"
        for name in required
        if name not in allowed
    ]
    return problems


def parse_permissions(aapt2_output: str) -> set[str]:
    return set(USES_PERMISSION.findall(aapt2_output))


def check_permissions(found: set[str], allowed: dict[str, str], required: list[str]) -> list[str]:
    problems = [
        f"إذن حساس مش في scripts/apk_permissions.json: {name}"
        for name in sorted(found)
        if name in SENSITIVE and name not in allowed
    ]
    problems += [f"إذن مطلوب ناقص من الـ APK: {name}" for name in required if name not in found]
    return problems


def normalize_sha1(value: str) -> str:
    return value.replace(":", "").strip().lower()


def check_signature(apksigner_output: str, expected: str) -> list[str]:
    found = {normalize_sha1(m) for m in SHA1_LINE.findall(apksigner_output)}
    if not found:
        return ["مش لاقي بصمة SHA-1 في ناتج apksigner (الـ APK مش متوقّع؟)"]
    if found != {normalize_sha1(expected)}:
        return [
            f"بصمة التوقيع اتغيرت: لقيت {', '.join(sorted(found))} والمتوقع {normalize_sha1(expected)}. "
            "الموبايل مش هيقبل التحديث فوق القديم. اتأكد إن app/android/keystores/debug.keystore ماتغيرش."
        ]
    return []


def find_tool(name: str) -> str:
    sdk = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    if not sdk:
        raise SystemExit(f"مش لاقي {name}: حدّد ANDROID_HOME أو --{name}")
    candidates = sorted(
        (Path(sdk) / "build-tools").glob(f"*/{name}"),
        key=lambda p: [int(x) if x.isdigit() else 0 for x in re.split(r"[.-]", p.parent.name)],
    )
    if not candidates:
        raise SystemExit(f"مش لاقي {name} في {sdk}/build-tools")
    return str(candidates[-1])


def run(cmd: list[str]) -> str:
    out = subprocess.run(cmd, capture_output=True, text=True)
    if out.returncode != 0:
        raise SystemExit(f"فشل {' '.join(cmd)}:\n{out.stdout}{out.stderr}")
    return out.stdout


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--aapt2")
    parser.add_argument("--apksigner")
    args = parser.parse_args()

    allowed, required = load_policy()
    perms_out = run([args.aapt2 or find_tool("aapt2"), "dump", "permissions", str(args.apk)])
    certs_out = run([args.apksigner or find_tool("apksigner"), "verify", "--print-certs", str(args.apk)])
    found = parse_permissions(perms_out)

    print("الأذونات في الـ APK:")
    for name in sorted(found):
        tag = allowed.get(name, "حساس ومش مسموح" if name in SENSITIVE else "عادي")
        print(f"  - {name} ({tag})")

    problems = (
        check_policy(allowed, required)
        + check_permissions(found, allowed, required)
        + check_signature(certs_out, SHA1_FILE.read_text())
    )
    for p in problems:
        print(f"✗ {p}")
    if problems:
        print(f"\n{len(problems)} مشكلة.")
        return 1
    print(f"✓ الأذونات تمام، والبصمة {normalize_sha1(SHA1_FILE.read_text())} ثابتة.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
