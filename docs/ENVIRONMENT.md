# البيئة والحسابات والمفاتيح

**الكمبيوتر:** مفيش أي حاجة بتتنزّل عليه (قرار 22). كل الشغل في المتصفح، والتجربة على موبايل أندرويد.

## فين كل حاجة بتحصل

| الحاجة | فين | مين |
|---|---|---|
| كتابة الكود والاختبارات | Claude Code في السحابة (claude.ai/code) | Claude Code |
| حفظ الكود | GitHub (مستودع private اسمه `ain.vision`: `ain-vision-org/ain.vision`) | Claude Code |
| بناء الـ APK | GitHub Actions، والملف بيتحط في Release اسمه `latest-debug` | أوتوماتيك |
| تدريب الموديل | Google Colab (GPU ببلاش) | إنت بتدوس Run all |
| الصور ورسم المربعات | Roboflow (موقع) | إنت |
| السيرفر | يتحدد في T16 (قرار 15) | Claude Code + خطوات متصفح منك |
| التجربة | موبايل أندرويد | إنت |

## بيئة Claude Code السحابية (اتأكدنا منها)

- مسطّب فيها: Python 3 وpip وpytest، وJava 21 وGradle، وNode، وDocker، وgit وgh. **Flutter مش مسطّب**، والـ SessionStart hook (`.claude/hooks/session-start.sh`) بيسطّبه لوحده في أول الجلسة السحابية (حوالي دقيقة) في `~/flutter`. النسخة مكتوبة في مكان واحد: `.flutter-version`. على جهاز شخصي الـ hook مابينزّلش حاجة، بيقول بس لو Flutter مش موجود.
- الحدود: حوالي 4 معالج، 16 جيجا رام، 30 جيجا مساحة. الأمر الواحد بياخد لحد 10 دقايق في المقدمة.
- **الشبكة: خليها Trusted (الافتراضي).** بتوصل لـ: GitHub، وpub.dev (حزم Flutter)، وstorage.googleapis.com (Flutter نفسه)، وكل `*.googleapis.com` (ومنها Gemini وجوجل كلاود)، وPyPI، وmaven.google.com وGradle، وDocker Hub.
- **مابتوصلش لـ:** Kaggle وRoboflow (عشان كده الداتا بتتنزّل في Colab مش في Claude Code)، وdl.google.com (أدوات أندرويد؛ عشان كده الـ APK بيتبني على GitHub Actions).
- البيئة بتتقفل لوحدها لو مفيش شغل، والملفات اللي اتعملها push محفوظة على GitHub.

## الحسابات (بالترتيب اللي هتحتاجها فيه)

| # | الحساب | إمتى | فين | ملاحظة |
|---|---|---|---|---|
| 1 | Claude Pro | ✅ عندك | — | فيه Claude Code السحابي وNetwork Secrets |
| 2 | GitHub | قبل T01 | 🌐 github.com | ببلاش. مستودع **private** اسمه `ain.vision` (`ain-vision-org/ain.vision`) |
| 3 | ربط GitHub بـ Claude | قبل T01 | 🌐 claude.ai/code | أول مرة بيطلب يسطّب «Claude GitHub App»: اختار **Only select repositories** ← `ain.vision` |
| 4 | GitHub على الموبايل | T03 | 📱 متصفح الموبايل | سجّل دخول عشان تنزّل الـ APK (المستودع private) |
| 5 | Kaggle + Roboflow | T05 | 🌐 | ببلاش. المفاتيح بتتحط في Colab Secrets بس |
| 6 | Google (Colab + Drive) | T06 | 🌐 | أي حساب جوجل |
| 7 | مفتاح Gemini | T08 | 🌐 aistudio.google.com | ببلاش ومن غير كارت (قرار 20: للتطوير بس) |
| 8 | الاستضافة | T16–T17 | 🌐 | يتحدد وقتها |

## ليه السيرفر، وليه الكارت؟

- **السيرفر** موجود عشان مفتاح Gemini **مايبقاش جوه التطبيق**. أي حد ينزّل الـ APK يقدر يطلّع أي مفتاح جواه ويستخدمه على حسابك. فالتطبيق بيكلّم سيرفرنا، والسيرفر بس هو اللي معاه المفتاح.
- **الكارت:** Google Cloud Run بيطلب «حساب فوترة» بكارت حتى لو الاستخدام جوه الحد المجاني، وفيه تنبيه ميزانية يحميك. **مش محتاجينه غير في M7.** كل اللي قبله (لحد نقطة تسليم 1) شغال من غير سيرفر ومن غير كارت.
- في T16 Claude Code هيعرض مقارنة بين Cloud Run وبديل مجاني من غير كارت، وإنت تختار.

## المفاتيح (أهم قسم)

**قاعدة:** المفتاح عمره ما يتكتب في الشات، ولا في الكود، ولا في git.

### مفتاح Gemini جوه بيئة Claude Code (Network Secret) — قبل T08
Claude Code بيستخدم المفتاح من غير ما يشوفه: البيئة بتضيفه للطلبات وهي خارجة.
1. 🌐 [aistudio.google.com](https://aistudio.google.com) ← **Get API key** ← **Create API key**. انسخه.
2. 🌐 [claude.ai/code](https://claude.ai/code) ← الإعدادات بتاعة البيئة (Environment) ← **Edit** ← **Network secrets** ← **Add secret**.
3. املا:
   - **Name:** `Gemini`
   - **Allowed websites:** `generativelanguage.googleapis.com`
   - **Custom headers:** غيّر الاسم من `Authorization` لـ `x-goog-api-key`، **وامسح الـ Prefix** (`Bearer`)، والصق المفتاح في **Value**.
4. **Add.** خلاص. قول لـ Claude Code «اتأكد إن الـ Network Secret بتاع Gemini شغال بطلب curl صغير».

### مفاتيح Kaggle وRoboflow (في Colab) — T06
🌐 في Colab: أيقونة المفتاح 🔑 على الشمال ← **Add new secret** بالأسامي اللي النوت بوك بيقول عليها.

### مفتاح السيرفر الحقيقي — T17
في مخزن الأسرار بتاع الاستضافة (Secret Manager في جوجل كلاود مثلًا). Claude Code هيكتبلك الخطوات.

### لو مفتاح اتسرّب بالغلط
امسحه فورًا من المكان اللي عملته فيه (AI Studio مثلًا) واعمل واحد جديد، وحطه تاني في نفس الأماكن.

## الموبايل
- أندرويد (قرار 8). آيفون بعدين (T28).
- مرة واحدة: اسمح للمتصفح «يثبّت تطبيقات من مصادر غير معروفة» لما يسألك.
- مش محتاج «خيارات المطوّر» ولا USB، لأن الـ APK بيتنزّل من الـ Release.
