package com.ainvision.ain

import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val offlineSpeech by lazy { OfflineSpeechRecognizer(this) }

    // T13: التطبيق بيظهر فوق قفل الشاشة **بس** لما يتفتح من تذكير (صفحته الكاملة زي المنبّه)،
    // مش طول الوقت (عشان «شوف» والتذكيرات مايتفتحوش من غير فتح القفل). صفحة التذكير لما تتقفل
    // بتبعت "release" على القناة دي فيرجع عادي.
    override fun onCreate(savedInstanceState: Bundle?) {
        allowOverLockScreen(fromReminder(intent))
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (fromReminder(intent)) allowOverLockScreen(true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "release") {
                allowOverLockScreen(false)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SPEECH_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "listen" -> offlineSpeech.listen(result)
                "cancel" -> {
                    offlineSpeech.cancel()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onStop() {
        offlineSpeech.cancel()
        super.onStop()
    }

    // flutter_local_notifications بيفتح التطبيق من الإشعار بالـ action ده.
    private fun fromReminder(intent: Intent?): Boolean = intent?.action == "SELECT_NOTIFICATION"

    private fun allowOverLockScreen(allow: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(allow)
            setTurnScreenOn(allow)
        }
    }

    companion object {
        const val CHANNEL = "com.ainvision.ain/lock_screen"
        const val SPEECH_CHANNEL = "com.ainvision.ain/offline_speech"
    }
}
