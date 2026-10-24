# model/ — الداتا والتدريب والتقييم

موديل YOLO للفلوس المصرية، بيتدرّب على Colab وبيتصدّر TFLite.

- Kaggle وRoboflow مش متاحين من Claude Code: التنزيل والتدريب في Colab (T06).
- ممنوع على git: `data/`، و`model/runs/`، وأوزان التدريب (`*.pt`)، والصور. ملف الـ `.tflite` النهائي بس مسموح (في `app/assets/model/`).
- المصادر والرخص: `DATA_SOURCES.md`.

## تجهيز الداتا (T05)

| الملف | فيه إيه |
|---|---|
| `classes.yaml` | جدول توحيد أسامي الفئات (الملف الوحيد اللي بيربط أسامي المصادر بفئاتنا) |
| `data_config.yaml` | نسب التقسيم، وحد التشابه، وكلمات الظروف في أسامي صورنا، والعدد المستهدف |
| `prepare_data.py` | الأمر الواحد: تحويل + تقسيم + تقرير |
| `ain_data/` | الكود: `convert.py` (القراية)، `dedup.py` (البصمة للصورة ولكل ورقة)، `split.py` (التقسيم والفحص)، `balance.py` (تكرار الفئات القليلة، T10)، `guess.py` (تخمين الأسامي الجديدة، T10)، `report.py` |

```bash
cd model
pip install -r requirements.txt
# 1) الأول: شوف الأسامي الحقيقية في كل مصدر وعددها واتربطت بإيه (مابيكتبش حاجة)
python prepare_data.py --source egycurrency=E --source roboflow=R --extra kaggle=K --ours O --list-names
# 2) راجع الأسامي على عينة صور، وخلي confirmed: true في classes.yaml للي اتأكدت منه
# 3) التجهيز (بيكتب في data/ain/: images/ labels/ data.yaml manifest.csv report.md)
python prepare_data.py --source egycurrency=E --source roboflow=R --extra kaggle=K --ours O
```

**المصادر (T10):** `--source اسم=فولدر` مصدر قوي، و`--extra اسم=فولدر` مصدر إضافي، وكل واحد بيتكرر. الاسم هو اللي في `source:` في `classes.yaml`.
المصدر اللي مفيهوش ولا مربع (أو ملف أساميه ناقص) بيتعدّى بسببه، والإضافي اللي فيه اسم مش متربط أو مش متأكد بيتعدّى كمان من غير ما يوقف.
الأسامي الجديدة بتطلع في `--list-names` بتخمين (`ain_data/guess.py`) وسطر جاهز لـ `classes.yaml` بـ `confirmed: false`.
`sources.csv` في `data/ain/`: كل مصدر دخل ولا لأ، وليه، وكام صورة.

بيقف قبل ما يكتب أي حاجة لو: فيه اسم مش في الجدول في مصدر قوي أو صورنا (2)، أو اسم لسه `confirmed: false` فيهم (3)، أو التقسيم فيه ورقة في قسمين (4).

**التقسيم:** الاختبار من صورنا بس، ومجموعات كاملة (نفس الورقة أو نفس اليوم) عشان ورق الاختبار يبقى ورق تاني وأيام تانية.
الداتا الجاهزة (كل مصدر غير صورنا) تدريب ومراجعة بس. نفس الصورة في مصدرين: نسخة المصدر الأقوى بس بتفضل. الصور اللي ليها نفس الأصل في Roboflow (`*_jpg.rf.*`)، أو شبه بعض بالبصمة (حتى لو مقلوبة)، أو **فيهم ورقة شبه بعض بالبصمة من جوه مربعها** (T10: نفس الورقة متركّبة على خلفيتين)، أو نفس رقم الورقة، بتروح قسم واحد. وأي صورة جاهزة شبه صورة اختبار بتتشال.

**وزن أكبر للفئات القليلة (T10):** فئة مربعاتها في التدريب أقل من نص الوسيط، صورها بتتكرر في `images/train` بس (`rep2_…`) لحد 4 مرات (`oversample:` في `data_config.yaml`). البلاستيك داخل في دي لوحده.

**أسامي صورنا:** `N<رقم الورقة>_<YYYYMMDD>_<كلمات الظروف>_<رقم>.jpg`، مثلًا `N012_20261101_day_folded_hand_near_plain_ph-samsung_01.jpg`. الكلمات في `data_config.yaml`.

## التدريب والتقييم (T06، T10)

| الملف | فيه إيه |
|---|---|
| `train_colab.ipynb` | بيشتغل على Colab (أو Kaggle كخطة بديلة): تنزيل الداتا بمفاتيح Secrets ← `prepare_data.py` ← تدريب YOLO11n (early stopping وحد 3.5 ساعة، وبيكمّل من `last.pt` لو Colab فصل) ← `money.tflite` ← تقييم ومقارنة بموديل T06 على نفس الصور ← حفظ على Drive. خطوات التشغيل بالعربي في أوله |
| `train_utils.py` | T10: لو Colab فصل، بيحسب لحد أنهي epoch يكمّل من `last.pt` في الوقت اللي فاضل (Ultralytics لوحده كان هيقف بدري) |
| `evaluate.py` | بيقرا `predictions.csv` (الصح، والموديل قال إيه، والثقة، والصورة «نضيفة» ولا لأ، وحجم الورقة)، ويحسب الأرقام مرتين (النضيفة وكل صور المراجعة) وحسب حجم الورقة (بعيدة/قريبة)، ويقترح الحدّين من النضيفة، ويكتب `reports/metrics.md`. مع `--baseline` بيحط موديل T06 جنب الجديد على نفس الصور |
| `STUDY_GUIDE.md` | دليل مذاكرة للتيم: الأدوات والملفات والمقاييس والقرارات وأسئلة المعيد |

```bash
cd model
python evaluate.py --predictions predictions.csv   # بيكتب reports/metrics.md
python evaluate.py --predictions predictions.csv --baseline predictions_t06.csv   # T10: ومعاه المقارنة بـ T06
```

إعدادات التقييم (النسبة المسموحة لـ «غلط وهو واثق»، وقاعدة الحد الواطي) في قسم `evaluate:` في `data_config.yaml`.
النوت بوك على git من غير نتايج؛ النسخة بالنتايج والرسومات بتتحفظ على Drive (`train_colab_results.ipynb`).

## الاختبارات
`cd model && pip install -r requirements-dev.txt && pytest` — بداتا وهمية: ملفات المربعات في `tests/fixtures/sources/`، والصور بتتولّد وقت الاختبار (مفيش صور على git).
