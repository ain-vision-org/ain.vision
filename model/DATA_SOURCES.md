# مصادر الداتا والرخص

كل مصدر بنستخدمه في تدريب موديل الفلوس، ورخصته، وإزاي بنذكره. الصور نفسها **مش على git** (بتتنزّل في Colab).

| المصدر | فين | الرخصة | بنستخدمه في | الحالة |
|---|---|---|---|---|
| Roboflow: New Egyptian Currency | [gp-nqw9c/new-egyptian-currency-mw2gd](https://universe.roboflow.com/gp-nqw9c/new-egyptian-currency-mw2gd/dataset/2)، **version 2** (10,469 صورة)، صاحبه gp | **CC BY 4.0** (صاحب المشروع اتأكد منها على صفحة المشروع في T06) | تدريب ومراجعة بس | اتختار في T06: مشروع mamdouh-radwan مالوش version ينفع يتنزّل. أسامي الفئات أرقام (رقم الفئة مش قيمة الفلوس)، وربطها بفئاتنا في `classes.yaml` (`source: roboflow`) |
| Kaggle: Egyptian Currency | [egyptiris/egyptian-currency](https://www.kaggle.com/datasets/egyptiris/egyptian-currency) | **مش محددة** (Kaggle بيقول unknown، اتقرت في T06): بنتعامل معاها «كل الحقوق محفوظة»، ومستخدمة **لمشروع تخرج بس** | تدريب ومراجعة بس | اتختار في T06. مفيهوش بلاستيك. صوره شكلها متركّبة على خلفيات (مش متصوّرة في الحقيقة)، فمش بتمثّل الظروف الحقيقية، وده سبب زيادة إن الاختبار يبقى من صورنا (T10) |
| Roboflow: EgyCurrency | [graduation-project-0cnim/egycurrency-detectron](https://universe.roboflow.com/graduation-project-0cnim/egycurrency-detectron)، آخر version (النوت بوك بيطبع رقمها: اكتبه هنا) | **CC0** (صاحب المشروع اتأكد منها على صفحة المشروع في T10): مش لازم نذكر المصدر، بس بنذكره | تدريب ومراجعة بس | اتضاف في T10 (الجزء الأول): صور موبايل. **صاحب المشروع راجع الأسامي بعينه في الوقفة 2: «new» طلع معكوس**: "10 pound" أغلبه بلاستيك (`egp10_polymer`) و"10 pound new" أغلبه ورق (`egp10_paper`). وفيه شوية خلط ورق/بلاستيك جوه "10 pound" و"20 pounds"؛ مقبول لأن القيمة واحدة (التطبيق بيقول القيمة، والتكرار بالقيمة)، بس دقة «ورق ولا بلاستيك» للعشرة والعشرين أقل. مصدر لوحده (`source: egycurrency` في `classes.yaml`) عشان أساميه ماتتلخبطش مع أرقام Roboflow. الفكة والجنيه (`0.25`، `0.50`، `1 pound` بالـ m وغيرها) في `ignore`، وأي صورة فيها واحد منهم بتتشال. غالبًا مفيهوش 20 بلاستيك |
| Roboflow: banha | [banha-university-dxs4z/egyptian-currency-psnkr](https://universe.roboflow.com/banha-university-dxs4z/egyptian-currency-psnkr)، آخر version | **CC BY 4.0** (صاحب المشروع اتأكد منها في T10): لازم نذكر المصدر | تدريب ومراجعة بس | مصدر قوي (T10). 12 فئة أسماؤها أرقام 0–11 بنفس ترتيب gp (صاحب المشروع راجعها بعينه في الوقفة 2). مفيهوش بلاستيك |
| Kaggle (إضافية) | `belalsafy/egyptian-new-currency-2023`، `belalsafy/egyptian-currency-new-2`، `belalsafy/new-egyptian-currency-1020`، `samuelayman/egyptian-new-currency-with-coins`، `alfager1111/egp-currency`، `nouredinmoustafa/egyptian-currency`، `m2riam/new-egyptian-currency`، `m2riam/egyptian-currency-dataset` | النوت بوك بيقرا رخصة كل واحدة من Kaggle ويكتبها في جدول المصادر (`sources.md` و`metrics.md`): **انقلها هنا بعد التشغيل** | تدريب ومراجعة بس | مصادر إضافية (T10، `USE_EXTRA`). اللي مفيهاش مربعات أو أساميها مش متربطة بتتعدّى بسببها. `m2riam_new` و`m2riam_dataset` أساميهم 0–13 بنفس ترتيب gp (12 و13 بلاستيك)، واتراجعوا في الوقفة 2؛ الباقي لسه من غير ربط فبيتعدّوا |
| صورنا إحنا | Google Drive (فولدر «تصوير الفلوس»)، والمراجعة على Roboflow (مشروعنا الخاص `ain-money`) | ملك المشروع | تدريب ومراجعة **واختبار** (الاختبار = فولدر `test - اختبار` بس، قاعدة 13.3) | T10b: `prepare_colab.ipynb`. الصور بتترفع من غير EXIF (مفيش مكان ولا اسم موبايل) |

## الداتا النهائية على Kaggle (T10b)
`prepare_colab.ipynb` بيحفظ الداتا بعد التجهيز (صورنا + المصادر الجاهزة) على Kaggle باسم `ain-money-data`، **خاصة (Private) ولازم تفضل خاصة**: فيها صورنا، وداتا رخصتها مش مفتوحة (egyptiris: «كل الحقوق محفوظة»، مشروع تخرج بس). جدول المصادر والرخص (`sources.md`) جوه الداتا نفسها. الصور بتترفع في كام جزء `.bin` (مش آلاف الملفات) عشان نوت بوك التدريب يقدر ينزّلها ملف ملف.

## CC BY 4.0 (Roboflow): لازم نعمل إيه
- نذكر المصدر: اسم الداتا، واسم صاحبها، واللينك، والرخصة، ونقول إننا غيّرنا فيها (وحّدنا الأسامي، وشلنا صور، وقسمناها من جديد).
- ده بيتكتب في: الملف ده، وتقرير المشروع، وشريحة في العرض.
- نص الذكر:
  > «New Egyptian Currency» (version 2) من gp على Roboflow Universe (https://universe.roboflow.com/gp-nqw9c/new-egyptian-currency-mw2gd)، رخصة CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). اتعدّلت: توحيد أسامي الفئات وإعادة التقسيم.

## مستويين للمصادر (T10)
قايمة المصادر في خلية الإعدادات في `prepare_colab.ipynb` (من T10c؛ `train_colab.ipynb` بياخد الداتا جاهزة من Kaggle): `STRONG_SOURCES` (egycurrency، roboflow، banha: بتدخل دايمًا) و`EXTRA_SOURCES` (Kaggle: لو `USE_EXTRA = True`).
لو نفس الصورة (أو شبهها خالص) في مصدرين، نسخة المصدر الأقوى بس هي اللي بتفضل: الترتيب في القايمة القوية، وبعدها الإضافية.
نص الذكر لـ banha:
> «egyptian-currency» من banha-university-dxs4z على Roboflow Universe، رخصة CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). اتعدّلت: توحيد أسامي الفئات وإعادة التقسيم.

## CC0 (EgyCurrency)
CC0 يعني صاحبها اتنازل عن حقوقه: مش لازم نذكره ولا في شروط. بنذكره برضه في التقرير عشان الأمانة:
> «EgyCurrency» (egycurrency-detectron) من graduation-project-0cnim على Roboflow Universe، رخصة CC0.

## Kaggle: لو الرخصة طلعت...
- CC0 أو CC BY أو أي رخصة مفتوحة: تمام، ونذكر المصدر بنفس الطريقة.
- «غير تجاري» (NC): ينفع طول ما المشروع مش بيكسب فلوس. لو حبينا نبيع التطبيق أو الموديل، لازم نشيل الداتا دي ونعيد التدريب.
- مش مكتوب رخصة خالص: نعتبرها «كل الحقوق محفوظة»، ونسأل صاحبها أو مانستخدمهاش.
- **ده اللي حصل (T06):** الرخصة طلعت unknown. صاحب المشروع قرر نستخدمها لمشروع التخرج بس (مش تجاري ومش بتتنشر لوحدها)، وده حد مكتوب في `reports/metrics.md`. في T10 ممكن نشيلها لما صورنا تيجي (`docs/PLAN.md`).

## اللي بنعمله في الداتا (عشان أي حد يعيده)
`python prepare_data.py ...` (في `model/`): بيوحّد الأسامي بـ `classes.yaml`، ويشيل الصور البايظة والمكررة، ويقسّم من غير ما نفس الورقة تبقى في قسمين، ويكتب `report.md` بالعدد. التفاصيل في `README.md`.
