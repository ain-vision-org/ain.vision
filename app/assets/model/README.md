# app/assets/model/

هنا بيتحط `money.tflite` (موديل الفلوس) اللي النوت بوك `model/train_colab.ipynb` بيطلّعه على Google Drive (T06). التطبيق بيستخدمه من T07.

`efficientdet-lite0.tflite` هو EfficientDet-Lite0 V1 من Google، بنفس الملف اللي [مثال TensorFlow الرسمي](https://github.com/tensorflow/examples/blob/master/lite/examples/object_detection/android/app/download_models.gradle) بينزّله للأندرويد. بصمته SHA-256 هي `2e04c53bfeac0ac2a30c057c7e2a777594ce39baaac35a92f74fb1e8c4fc4e0b`. الرخصة Apache 2.0 زي ما هو مكتوب في بيانات الموديل، ونسختها في `efficientdet-license.txt`. `efficientdet-labelmap.txt` من الموديل بنفس ترتيب الفئات.
