package com.example.nuvora_app

import android.content.Intent
import android.net.Uri
import android.provider.Telephony
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "nuvora.rider/phone"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                val number = call.argument<String>("number")?.trim()
                if (number.isNullOrEmpty()) {
                    result.success(false)
                    return@setMethodCallHandler
                }

                try {
                    when (call.method) {
                        // ACTION_DIAL always opens the phone's default dialer and
                        // only fills the number in; it never places the call.
                        "dial" -> {
                            startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$number")))
                            result.success(true)
                        }
                        // ACTION_SENDTO pinned to the default message app skips the
                        // "open with" chooser and opens that app with the buyer,
                        // the number and the message already in it.
                        "sms" -> {
                            val body = call.argument<String>("body") ?: ""
                            val intent = Intent(
                                Intent.ACTION_SENDTO,
                                Uri.parse("smsto:$number"),
                            ).apply {
                                putExtra("sms_body", body)
                                putExtra(Intent.EXTRA_TEXT, body)
                            }
                            Telephony.Sms.getDefaultSmsPackage(this)?.let(intent::setPackage)
                            startActivity(intent)
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.success(false)
                }
            }
    }
}
