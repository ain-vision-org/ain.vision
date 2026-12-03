"""اختبارات scripts/check_apk.py بنواتج aapt2/apksigner وهمية، واختبار بصمة الـ debug keystore."""

import shutil
import subprocess

import pytest

import check_apk
from conftest import REPO

ALLOWED = {"android.permission.CAMERA": "T02", "android.permission.INTERNET": "T03"}
REQUIRED = ["android.permission.CAMERA"]
SHA1 = "0E:CD:12:60:FC:57:AE:30:DB:51:EA:A6:BD:64:30:1F:B9:06:C0:E5"


def aapt2_output(*perms: str) -> str:
    lines = ["package: com.ainvision.ain", "permission: com.ainvision.ain.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION"]
    lines += [f"uses-permission: name='{p}'" for p in perms]
    return "\n".join(lines) + "\n"


def check(*perms: str) -> list[str]:
    found = check_apk.parse_permissions(aapt2_output(*perms))
    return check_apk.check_permissions(found, ALLOWED, REQUIRED)


def test_camera_and_normal_permissions_pass():
    assert check(
        "android.permission.CAMERA",
        "android.permission.INTERNET",
        "com.ainvision.ain.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
    ) == []


def test_unlisted_normal_permission_passes():
    assert check("android.permission.CAMERA", "android.permission.WAKE_LOCK") == []


@pytest.mark.parametrize(
    "perm",
    [
        "android.permission.RECORD_AUDIO",
        "android.permission.WRITE_EXTERNAL_STORAGE",
        "android.permission.READ_EXTERNAL_STORAGE",
        "android.permission.MANAGE_EXTERNAL_STORAGE",
        "android.permission.READ_MEDIA_IMAGES",
        "android.permission.ACCESS_FINE_LOCATION",
        "android.permission.POST_NOTIFICATIONS",
        "android.permission.SCHEDULE_EXACT_ALARM",
        "android.permission.FOREGROUND_SERVICE_MICROPHONE",
        "com.android.voicemail.permission.ADD_VOICEMAIL",
    ],
)
def test_sensitive_permission_not_in_list_fails(perm):
    problems = check("android.permission.CAMERA", perm)
    assert len(problems) == 1 and perm in problems[0]


def test_sensitive_permission_in_list_passes():
    allowed = {**ALLOWED, "android.permission.RECORD_AUDIO": "T18"}
    found = check_apk.parse_permissions(
        aapt2_output("android.permission.CAMERA", "android.permission.RECORD_AUDIO")
    )
    assert check_apk.check_permissions(found, allowed, REQUIRED) == []


def test_missing_camera_fails():
    problems = check("android.permission.INTERNET")
    assert problems == ["إذن مطلوب ناقص من الـ APK: android.permission.CAMERA"]


def test_parses_max_sdk_and_sdk23_lines():
    out = (
        "uses-permission: name='android.permission.WRITE_EXTERNAL_STORAGE' maxSdkVersion='28'\n"
        "uses-permission-sdk-23: name='android.permission.READ_CONTACTS'\n"
    )
    assert check_apk.parse_permissions(out) == {
        "android.permission.WRITE_EXTERNAL_STORAGE",
        "android.permission.READ_CONTACTS",
    }


def test_policy_needs_task_id_and_required_in_allowed():
    assert check_apk.check_policy(ALLOWED, REQUIRED) == []
    problems = check_apk.check_policy({"android.permission.CAMERA": ""}, ["android.permission.X"])
    assert len(problems) == 2


def test_real_policy_file_is_valid():
    allowed, required = check_apk.load_policy()
    assert check_apk.check_policy(allowed, required) == []
    assert "android.permission.CAMERA" in required
    # الأذونات الحساسة: الكاميرا (T02)، التذكيرات (T13)، المايك بعد ضغطة (T18).
    assert {p for p in allowed if p in check_apk.SENSITIVE} == {
        "android.permission.CAMERA",
        "android.permission.RECORD_AUDIO",
        "android.permission.POST_NOTIFICATIONS",
        "android.permission.USE_EXACT_ALARM",
        "android.permission.SCHEDULE_EXACT_ALARM",
        "android.permission.USE_FULL_SCREEN_INTENT",
    }
    assert allowed["android.permission.RECORD_AUDIO"] == "T18"


def apksigner_output(sha1: str) -> str:
    return (
        "Signer #1 certificate DN: CN=Android Debug, O=Android, C=US\n"
        "Signer #1 certificate SHA-256 digest: 6b5b\n"
        f"Signer #1 certificate SHA-1 digest: {sha1}\n"
    )


def test_signature_matches_expected():
    assert check_apk.check_signature(apksigner_output("0ecd1260fc57ae30db51eaa6bd64301fb906c0e5"), SHA1) == []


def test_signature_changed_fails():
    problems = check_apk.check_signature(apksigner_output("a" * 40), SHA1)
    assert len(problems) == 1 and "اتغيرت" in problems[0]


def test_signature_missing_fails():
    assert len(check_apk.check_signature("DOES NOT VERIFY\n", SHA1)) == 1


@pytest.mark.skipif(shutil.which("keytool") is None, reason="keytool مش متسطّب")
def test_debug_keystore_sha1_is_pinned():
    keystore = REPO / "app/android/keystores/debug.keystore"
    out = subprocess.run(
        ["keytool", "-list", "-v", "-keystore", str(keystore), "-storepass", "android", "-alias", "androiddebugkey"],
        capture_output=True, text=True, check=True,
    ).stdout
    sha1 = next(line.split("SHA1:")[1] for line in out.splitlines() if "SHA1:" in line)
    expected = (REPO / "app/android/keystores/debug.sha1").read_text()
    assert check_apk.normalize_sha1(sha1) == check_apk.normalize_sha1(expected)


def test_debug_keystore_is_tracked_not_ignored():
    path = "app/android/keystores/debug.keystore"
    ignored = subprocess.run(["git", "check-ignore", "-q", "--no-index", path], cwd=REPO).returncode == 0
    assert not ignored
