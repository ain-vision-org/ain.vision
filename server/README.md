# server/ — السيرفر (Python · FastAPI)

السيرفر هو الوحيد اللي معاه مفاتيح الخدمات (Gemini، الصوت). التطبيق بيكلّمه، وهو بيكلّم الخدمات.

- بيتعمل في **T04** (`/health` بس)، والشغل الحقيقي في **T16**. مكان الاستضافة لسه (قرار 15).
- `.env.example` فيه **أسامي** المفاتيح بس. المفاتيح الحقيقية عمرها ما تتحط في git: الخطوات في `docs/ENVIRONMENT.md`.
- الأوامر (بعد T04): `cd server && pip install -r requirements.txt && uvicorn main:app --reload` · `pytest`
