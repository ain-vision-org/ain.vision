# server/ — السيرفر (Python · FastAPI)

السيرفر هو الوحيد اللي معاه مفاتيح الخدمات (Gemini، الصوت). التطبيق بيكلّمه، وهو بيكلّم الخدمات.

- دلوقتي فيه `/health` بس (T04)، والشغل الحقيقي في **T16**. مكان الاستضافة لسه (قرار 15)، و**مفيش رفع (deploy)** قبل T17.
- `settings.toml`: المكان الوحيد لأسامي موديلات Gemini (قرار 23). لو جوجل غيّرت اسم موديل: غيّره هنا بس.
- `.env.example` فيه **أسامي** المفاتيح بس. المفاتيح الحقيقية عمرها ما تتحط في git: الخطوات في `docs/ENVIRONMENT.md`.
- `Dockerfile`: الـ CI بيبنيه ويشغّله ويجرّب `/health`، من غير ما يرفعه في أي حتة.

## الأوامر
- التشغيل محليًا: `cd server && pip install -r requirements.txt && uvicorn main:app --reload`
- الاختبارات: `cd server && pip install -r requirements-dev.txt && pytest`
