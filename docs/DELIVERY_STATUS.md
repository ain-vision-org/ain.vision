# AIN Vision — delivery status and verification

Last verified: 2026-12-03. This file separates implemented code, CI results, Render deployment, and device-only evidence. A "passed CI" label **does not** mean the feature has passed an accessibility or real-world device test.

## Verified online / build
- Private repo: `ain-vision-org/ain.vision`, branch `main`.
- Render Web Service: `ain.vision`, URL `https://ain-vision.onrender.com`, Free CPU/Docker service, auto-deploys from main; `GET /health` implemented in FastAPI. Render reported deploy status `live` for commit `c3ac0e49`. Route-level smoke tests live in `.github/workflows/render-smoke.yml`; their first successful result is needed before declaring the public endpoint externally verified.
- Free Arabic/English OCR on Render: Tesseract under `POST /v1/ocr`, raw JPEG/PNG/WebP, no image or OCR result persistence by app code. Explicit consent from user settings, size/rate limits, timeout. On a free plan the service may sleep/cold-start or run out of available time; no guaranteed availability. OCR accuracy requires genuine Arabic-language evaluation and **must not** be used to infer medication dosage.
- Flutter APK: `https://github.com/ain-vision-org/ain.vision/releases/tag/latest-debug`; `ain-debug.apk` has a stable debug signing key so upgrades can be installed on top of older debug versions. **Debug APK, not a production-signed Play Store binary.**
- On-device money: YOLO11n TFLite, conservative confidence threshold 0.90. Model SHA-256 on Drive T10c: `33ae877b2097b9a52474f6e01eed5a851004bf2fb08c3b7dbeab036137ade2f5`; GitHub's TFLite blob object SHA `b5a5e5a0cf73fb8885138ca09155d443d7a04e89` matches the Drive-exported model's Git blob SHA. **T10c is already bundled in the app.** This was verified by binary hashing on 2026-12-03.
- T10c model evaluation: 1,208 clean validation images containing 1,867 notes; 98.0% top-one prediction accuracy. At 0.90 high-confidence threshold, 4 confident errors (0.2%) and 669 unsure (35.8%) on clean validation set. Real-world hold-out test photos not yet collected; **do not present these as deployed accuracy or clinical/safety guarantees**. Coins and non-EGP training remain unfinished; Kaggle image-data license remains unresolved for anything beyond educational research.
- Offline reminders, push notification schedule, editing and dismissal, initial privacy/audio preferences and TalkBack labels.
- On-device `speech_to_text` on Android for opt-in Egyptian Arabic commands, with typed fallback. Note: Android's speech recognizer depends on device OS/model packs and is **not necessarily an independently open-source recognizer**. No recording starts automatically.
- User-initiated Flutter `اقرأ المكتوب` camera OCR via Render, with explicit settings consent; TTS reads text on the phone. API may be unavailable without internet.

## Work in progress
- Generic object detection using packaged EfficientDet-Lite0 (80 classes) and explicit disclaimer "not for navigation": [PR #32](https://github.com/ain-vision-org/ain.vision/pull/32). This identifies object labels, **not** a full semantic or safe scene description.
- Deterministic voice reminder management ("عندي إيه النهارده؟", edit/delete with confirmation, repeat, faster/slower): [PR #33](https://github.com/ain-vision-org/ain.vision/pull/33).
- Real-world OCR reading of medicine packaging and camera performance must be manually tested with a screen reader, diverse lighting and physical Android devices.

## Not finished — do not claim otherwise
- Open-ended conversational AI and full multimodal VLM, full Egyptian offline STT guaranteed on all devices, natural Egyptian generated TTS parity, continuous automatic descriptions, complete multi-note session counting, foreign currency detection, a complete independent money test set, real blind-user usability study, headset controls, full opt-in feedback pipeline, English/iOS/Play Store release.
- Production deployment, service quotas and privacy review need further testing. Render Free has no GPU, sleeps, and is not suitable for a large VLM. No database is required for the local reminder features, and no paid GPU or Gemini key is configured.

## Demo plan (safe)
1. Install `ain-debug.apk` from the tagged GitHub Release; do not uninstall the previous build if preserving reminders.
2. Open onboarding; choose offline speech voice and privacy consent.
3. In airplane mode, show Egyptian notes to `شوف`; demonstrate confidence/uncertainty instead of overstating certainty. Test old paper and polymer, both sides, distant shots.
4. Add/take/snooze a reminder with the manual family UI.
5. For OCR, enable online privacy consent and internet, tap `اقرأ المكتوب` with a test label, verify literal reading and failure behavior.
6. For `اتكلم`, test an explicit reminder command on the actual Android recognizer and the typing fallback.
7. Do not demo GPS navigation, counterfeit detection or medication advice. Explain uncertain visual output is advisory only.

## Evidence to collect before grading as fully complete
- APK install/upgrade and microphone/camera permission flow on target phone.
- 50 spoken Egyptian commands, measured recognition/error counts; 10 real reminders with different time expressions, plus edit/delete confirmation.
- At least 10 never-seen photos of each banknote class, including polymer; record confident wrong / unsure and timing.
- 50 real printed Arabic/English samples for OCR, including medicine labels; count missing/incorrect words and check response time.
- User study with TalkBack and, where feasible, visually impaired participants with informed consent.
- Build/release job log, Render Live logs, Render smoke workflow result; never call unverified endpoints "tested".
