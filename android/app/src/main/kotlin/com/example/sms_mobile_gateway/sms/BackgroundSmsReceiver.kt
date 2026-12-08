package com.example.sms_mobile_gateway.sms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject

class BackgroundSmsReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action == "com.example.sms_mobile_gateway.SEND_SMS_BACKGROUND" ||
            action == "com.google.android.c2dm.intent.RECEIVE") {

            val powerManager = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
            val wakeLock = powerManager?.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "SmsMobileGateway:BackgroundDispatchWakeLock"
            )
            wakeLock?.acquire(10000)

            val phone = intent.getStringExtra("to") ?: intent.getStringExtra("phone") ?: intent.getStringExtra("phoneNumber")
            val message = intent.getStringExtra("message") ?: intent.getStringExtra("body") ?: intent.getStringExtra("text")
            val callbackUrl = intent.getStringExtra("callback_url") ?: intent.getStringExtra("webhook_url")
            val messageId = intent.getStringExtra("message_id") ?: intent.getStringExtra("id") ?: "sms_bg_${System.currentTimeMillis()}"
            val subId = if (intent.hasExtra("subscriptionId")) intent.getIntExtra("subscriptionId", -1) else null

            if (!phone.isNullOrEmpty() && !message.isNullOrEmpty()) {
                val bridge = SmsManagerBridge()
                val result = bridge.sendSms(
                    context = context,
                    phoneNumber = phone,
                    message = message,
                    subscriptionId = if (subId != null && subId >= 0) subId else null,
                    customMessageId = messageId
                )

                // If callback URL was provided with the SMS info, send background HTTP callback
                if (!callbackUrl.isNullOrEmpty() && callbackUrl.startsWith("http")) {
                    CoroutineScope(Dispatchers.IO).launch {
                        sendHttpCallback(
                            callbackUrl = callbackUrl,
                            messageId = messageId,
                            phone = phone,
                            status = if (result["success"] == true) "SENT" else "FAILED",
                            errorMessage = result["errorMessage"] as? String
                        )
                    }
                }
            }

            wakeLock?.release()
        }
    }

    private fun sendHttpCallback(
        callbackUrl: String,
        messageId: String,
        phone: String,
        status: String,
        errorMessage: String?
    ) {
        try {
            val url = URL(callbackUrl)
            val conn = url.openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.connectTimeout = 8000
            conn.readTimeout = 8000
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json; charset=UTF-8")

            val json = JSONObject().apply {
                put("event", "sms.status_update")
                put("id", messageId)
                put("recipient", phone)
                put("status", status)
                put("timestamp", System.currentTimeMillis())
                if (errorMessage != null) {
                    put("errorMessage", errorMessage)
                }
            }

            OutputStreamWriter(conn.outputStream).use { writer ->
                writer.write(json.toString())
                writer.flush()
            }

            conn.responseCode
            conn.disconnect()
        } catch (_: Exception) {}
    }
}
