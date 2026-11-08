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


def download_prepared(dataset: str, dest, run_cli) -> tuple[str, int | None]:
    """T10c: تنزيل ain-money-data لـ dest ملف ملف (ain_data/kaggle_pack.py بيشرح ليه):
    1. الحالة ورقم آخر نسخة. لو الحالة مش ready: بيوقف برسالة واضحة (استنى وشغّل تاني).
    2. الملفات الصغيرة وshards.json بـ `-f`، برقم النسخة. لو أول ملف فشل بالرقم: من غير رقم (ده اللي نجح مع
       صاحب المشروع: `kaggle datasets download -d X -f data.yaml`).
    3. كل جزء بـ `-f`، والحجم وعدد الملفات بيتراجعوا، وبيتفك.
    run_cli(args) -> (كود الخروج، الناتج). بيرجّع (الطريقة، رقم النسخة)، أو RuntimeError بالسبب."""
    import shutil
    from pathlib import Path

    from ain_data import kaggle_pack as kp

    dest = Path(dest)
    shutil.rmtree(dest, ignore_errors=True)
    dest.mkdir(parents=True)
    code, out = run_cli(["datasets", "status", dataset, "--format", "json(status,current_version_number)"])
    version = parse_version(out) if code == 0 else None
    status = parse_status(out) if code == 0 else None
    if status and status != "ready":
        raise RuntimeError(f"{dataset} is not ready on Kaggle yet (status: {status}). It is still being processed "
                           "after the upload: wait a few minutes, then Run all again.")

    def get(handle, name):
        code, out = run_cli(["datasets", "download", handle, "-f", name, "-p", str(dest), "--unzip", "-q"])
        if code == 0 and (dest / name).is_file():
            return True, ""
        here = sorted(p.name for p in dest.iterdir())[:20]  # لو نزل باسم تاني، الرسالة تقول اسمه
        return False, f"{out.strip()[-300:] or 'no message'} (files here: {', '.join(here) or 'none'})"

    handles = [f"{dataset}/{version}", dataset] if version else [dataset]
    errors = []
    for handle in handles:
        ok, why = get(handle, kp.SHARDS_FILE)
        if ok:
            break
        errors.append(f"{handle} -f {kp.SHARDS_FILE}: {why}")
    else:
        raise RuntimeError(
            f"Could not download {kp.SHARDS_FILE} from {dataset}:\n- " + "\n- ".join(errors)
            + "\nIf the dataset has thousands of separate files and no shards.json, it was saved by the old "
            "prepare_colab.ipynb: run prepare_colab.ipynb again (from main) so it saves the data in a few large files.")
    method = "kaggle file by file" + (f" (version {version})" if handle != dataset else " (newest version)")
    for name in kp.SMALL_FILES:
        ok, why = get(handle, name)
        if not ok and name in kp.REQUIRED_SMALL:
            raise RuntimeError(f"Could not download {name} from {handle}: {why}")
    info = kp.read_shards(dest / kp.SHARDS_FILE)
    for i, entry in enumerate(info["shards"], 1):
        ok, why = get(handle, entry["name"])
        if not ok:
            raise RuntimeError(f"Could not download part {i}/{len(info['shards'])} ({entry['name']}) from {handle}: {why}")
        kp.unpack_shard(dest / entry["name"], entry, dest)
        print(f"part {i}/{len(info['shards'])}: {entry['files']} files")
    return method, version
