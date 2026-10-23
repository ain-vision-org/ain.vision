# model/ — الداتا والتدريب والتقييم

موديل YOLO للفلوس المصرية، بيتدرّب على Colab وبيتصدّر TFLite.

- سكريبتات الداتا في **T05**، ونوت بوك التدريب و`evaluate.py` في **T06**.
- Kaggle وRoboflow مش متاحين من Claude Code: التنزيل والتدريب في Colab.
- ممنوع على git: `data/`، و`model/runs/`، وأوزان التدريب (`*.pt`)، والصور. ملف الـ `.tflite` النهائي بس مسموح (في `app/assets/model/`).
- الأوامر (بعد T05/T06): `cd model && pytest` · `cd model && python evaluate.py`
