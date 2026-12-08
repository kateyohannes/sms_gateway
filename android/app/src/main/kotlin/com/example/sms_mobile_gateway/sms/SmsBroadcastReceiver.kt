package com.example.sms_mobile_gateway.sms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Telephony
import android.telephony.SmsMessage

class SmsBroadcastReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return

        try {
            val messages: Array<SmsMessage>? = Telephony.Sms.Intents.getMessagesFromIntent(intent)
            if (messages.isNullOrEmpty()) return

            val sender = messages[0].originatingAddress ?: "Unknown"
            val timestamp = messages[0].timestampMillis

            val bodyBuilder = StringBuilder()
            for (msg in messages) {
                val part = msg.displayMessageBody
                if (!part.isNullOrEmpty()) {
                    bodyBuilder.append(part)
                }
            }
            val body = bodyBuilder.toString()

            val subscriptionId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                intent.getIntExtra("subscription", intent.getIntExtra("subscription_id", -1))
            } else {
                -1
            }

            val messageId = "inc_${System.currentTimeMillis()}_${sender.hashCode().toString(16)}"

            val payload = mapOf(
                "id" to messageId,
                "sender" to sender,
                "body" to body,
                "timestamp" to timestamp,
                "subscriptionId" to subscriptionId,
                "isRead" to false
            )

            SmsMessageBuffer.addIncomingMessage(payload)

        } catch (e: Exception) {
            // Protect receiver from unhandled crash
        }
    }
}
