"""T10: حساب التكملة من last.pt لو Colab فصل (النوت بوك بيستخدمه، ومتختبر من غير GPU).

Ultralytics بيعيد حد الوقت (time) كله من الأول بعد التكملة، وفي وضع الوقت بيقارن عدد epochs الجلسة الجديدة
برقم الـ epoch من أول التدريب، فبيقف بدري. عشان كده في التكملة بنلغي وضع الوقت، ونحط عدد epochs بيكمّل الوقت اللي فاضل.
"""

from __future__ import annotations

import csv
import math
from pathlib import Path


def read_times(results_csv: Path) -> list[float]:
    """عمود time من results.csv (ثواني من أول الجلسة، وبيرجع صفر بعد كل تكملة)."""
    with open(results_csv, encoding="utf-8") as f:
        rows = [{k.strip(): v for k, v in r.items()} for r in csv.DictReader(f)]
    return [float(r["time"]) for r in rows]


def seconds_used(times: list[float]) -> float:
    """وقت التدريب كله: آخر قيمة في كل جلسة (الجلسة الجديدة بتبدأ لما الرقم يقل)."""
    return sum(a for a, b in zip(times, times[1:] + [0.0]) if b < a)


def resume_epochs(times: list[float], max_hours: float) -> int:
    """العدد الكلي للـ epochs (من أول التدريب) اللي يخلّص في الوقت الباقي من max_hours. epoch واحدة زيادة على الأقل."""
    done = len(times)
    if not done:
        return 1
    used = seconds_used(times)
    left = max(0.0, max_hours * 3600 - used)
    return done + max(1, math.floor(left / (used / done)))


def unpack_inner_zips(root) -> list[str]:
    """T10c: Kaggle بيرجّع الفولدرات اللي اترفعت بـ --dir-mode zip كملفات zip جوه الداتا (images.zip، labels.zip).
    بيفكّ كل واحد في فولدر بنفس الاسم ويمسح الـ zip. لو الـ zip جواه فولدر بنفس الاسم (images/images/...)
    بيطلّعه خطوة لفوق. بيرجّع أسامي اللي اتفكّوا."""
    import shutil
    import zipfile
    from pathlib import Path

    root = Path(root)
    done = []
    for archive in sorted(root.glob("*.zip")):
        target = root / archive.stem
        with zipfile.ZipFile(archive) as z:
            z.extractall(target)
        archive.unlink()
        nested = target / archive.stem
        if nested.is_dir() and len(list(target.iterdir())) == 1:
            tmp = root / f".{archive.stem}_tmp"
            nested.rename(tmp)
            target.rmdir()
            tmp.rename(target)
        done.append(archive.stem)
    return done


def data_fingerprint(manifest) -> str:
    """بصمة قصيرة لنسخة الداتا (من manifest.csv: كل صورة في أنهي قسم). نفس البصمة = نفس التقسيم بالظبط."""
    import hashlib
    from pathlib import Path

    return hashlib.sha1(Path(manifest).read_bytes()).hexdigest()[:12]


def check_same_data(downloaded_manifest, run_folders) -> str:
    """T10c: التكملة من last.pt أو TRAINED_RUN لازم تبقى على نفس نسخة الداتا اللي التدريب بدأ عليها، وإلا
    التدريب يكمّل على تقسيم تاني، أو التقييم يبقى على صور مراجعة الموديل شافها في التدريب (أرقام أحسن من الحقيقة).
    run_folders: فولدرات التدريب القديم (فيها data_manifest.csv لو اتحفظ). بيرجّع بصمة الداتا المنزّلة،
    وبيوقف (RuntimeError) لو فيه manifest محفوظ ومختلف. لو مفيش محفوظ (تدريب قبل T10c) بيكمّل من غير فحص."""
    from pathlib import Path

    new = data_fingerprint(downloaded_manifest)
    for folder in run_folders:
        saved = Path(folder) / "data_manifest.csv"
        if saved.is_file():
            old = data_fingerprint(saved)
            if old != new:
                raise RuntimeError(
                    f"The training in {folder} started on another version of the data ({old}), but Kaggle now has {new} "
                    "(prepare_colab.ipynb was run again). Continuing would mix two splits and give numbers better than "
                    "the truth. Start a new training: clear TRAINED_RUN, or move the unfinished run folder out of ain/T10c.")
    return new


REQUIRED_FILES = ("images.zip", "labels.zip", "data.yaml", "manifest.csv")  # من prepare_colab.ipynb (--dir-mode zip)
OPTIONAL_FILES = ("report.md", "sources.md", "ours_summary.md")


def parse_version(text: str) -> int | None:
    """رقم النسخة من ناتج `kaggle datasets status X --format json(status,current_version_number)`.
    أقل من 1 = مش معروف (kagglesdk بيرجّع 0 لو الرقم مش موجود)."""
    import re

    m = re.search(r'"current_version_number"\s*:\s*(\d+)', text or "")
    return int(m.group(1)) if m and int(m.group(1)) >= 1 else None


def parse_status(text: str) -> str | None:
    """حالة الداتا (ready، pending، error ...) من نفس الناتج."""
    import re

    m = re.search(r'"status"\s*:\s*"([a-z_]+)"', text or "")
    return m.group(1) if m else None


def download_prepared(dataset: str, dest, run_cli, hub_download) -> tuple[str, int | None]:
    """T10c: تنزيل ain-money-data لـ dest، بأكتر من طريقة:
    1. الحالة ورقم آخر نسخة (`kaggle datasets status --format json(status,current_version_number)`). لو الحالة
       مش ready (النسخة لسه بتتجهّز على Kaggle بعد الرفع): بيوقف برسالة واضحة.
    2. `kaggle datasets download owner/slug/N`: النسخة صريحة (من غير رقم Kaggle رجّع 404 للداتا الخاصة في أول تشغيل).
    3. لو فشل: ملف ملف (`-f images.zip` ...): طلب تاني مش محتاج الـ zip الكامل بتاع النسخة.
    4. لو فشل: kagglehub (hub_download: النوت بوك بيشغّله بمهلة ومن غير كاش Colab).
    run_cli(args) -> (كود الخروج، الناتج). hub_download(handle) -> فولدر اللي نزل.
    بيرجّع (الطريقة، رقم النسخة)، أو RuntimeError فيه سبب فشل كل طريقة."""
    import shutil
    from pathlib import Path

    dest = Path(dest)
    errors = []
    code, out = run_cli(["datasets", "status", dataset, "--format", "json(status,current_version_number)"])
    version = parse_version(out) if code == 0 else None
    status = parse_status(out) if code == 0 else None
    if status and status != "ready":
        raise RuntimeError(f"{dataset} is not ready on Kaggle yet (status: {status}). It is still being processed "
                           "after the upload: wait a few minutes, then Run all again.")
    if version is None:
        errors.append(f"version number: {out.strip()[-300:]}")
    handle = f"{dataset}/{version}" if version else dataset

    def fresh():
        shutil.rmtree(dest, ignore_errors=True)
        dest.mkdir(parents=True)

    fresh()
    code, out = run_cli(["datasets", "download", handle, "-p", str(dest), "--unzip", "-q"])
    if code == 0 and any(dest.iterdir()):
        return "kaggle", version
    errors.append(f"kaggle datasets download {handle}: {out.strip()[-300:]}")

    fresh()
    missing = []
    for name in REQUIRED_FILES + OPTIONAL_FILES:
        code, out = run_cli(["datasets", "download", handle, "-f", name, "-p", str(dest), "--unzip", "-q"])
        if name in REQUIRED_FILES and (code != 0 or not (dest / name).is_file()):
            missing.append(f"{name}: {out.strip()[-200:]}")
            break
    if not missing:
        return "kaggle (file by file)", version
    errors.append("kaggle file by file: " + "; ".join(missing))

    shutil.rmtree(dest, ignore_errors=True)
    try:
        got = Path(hub_download(f"{dataset}/versions/{version}" if version else dataset))
        shutil.copytree(got, dest)
        return "kagglehub", version
    except Exception as exc:  # noqa: BLE001 - كل الأسباب بتتجمع في رسالة واحدة
        errors.append(f"kagglehub: {str(exc)[-300:]}")
    raise RuntimeError("Could not download " + dataset + ":\n- " + "\n- ".join(errors))
