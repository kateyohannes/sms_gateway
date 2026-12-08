package com.example.sms_mobile_gateway.sms

import android.Manifest
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.SmsManager
import androidx.core.content.ContextCompat
import java.util.UUID

class SmsManagerBridge {

    fun sendSms(
        context: Context,
        phoneNumber: String,
        message: String,
        subscriptionId: Int? = null,
        customMessageId: String? = null
    ): Map<String, Any?> {
        // 1. Permission check
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.SEND_SMS) != PackageManager.PERMISSION_GRANTED) {
            return mapOf(
                "success" to false,
                "errorCode" to "SMS_PERMISSION_DENIED",
                "errorMessage" to "SEND_SMS permission has not been granted."
            )
        }

        // 2. Input validations & sanitization
        val trimmed = phoneNumber.trim()
        if (trimmed.isEmpty()) {
            return mapOf(
                "success" to false,
                "errorCode" to "INVALID_PHONE_NUMBER",
                "errorMessage" to "Phone number cannot be empty."
            )
        }

        // Remove whitespace, dashes, parens while keeping leading + and digits
        val cleanPhone = trimmed.replace(Regex("[\\s\\-\\(\\)]"), "")
        if (cleanPhone.isEmpty() || !cleanPhone.matches(Regex("^\\+?[0-9]{3,15}$"))) {
            return mapOf(
                "success" to false,
                "errorCode" to "INVALID_PHONE_NUMBER",
                "errorMessage" to "Phone number '$trimmed' is not in a valid dialable format."
            )
        }

        if (message.isEmpty()) {
            return mapOf(
                "success" to false,
                "errorCode" to "EMPTY_MESSAGE",
                "errorMessage" to "SMS message body cannot be empty."
            )
        }

        val messageId = customMessageId ?: "sms_${UUID.randomUUID().toString().replace("-", "").substring(0, 12)}"

        // 3. Resolve SmsManager (with dual SIM / subscription support)
        val smsManager: SmsManager = try {
            if (subscriptionId != null && subscriptionId >= 0 && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val sm = context.getSystemService(SmsManager::class.java)
                sm?.createForSubscriptionId(subscriptionId) ?: sm ?: @Suppress("DEPRECATION") SmsManager.getDefault()
            } else if (subscriptionId != null && subscriptionId >= 0 && Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                @Suppress("DEPRECATION")
                SmsManager.getSmsManagerForSubscriptionId(subscriptionId)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                context.getSystemService(SmsManager::class.java) ?: @Suppress("DEPRECATION") SmsManager.getDefault()
            } else {
                @Suppress("DEPRECATION")
                SmsManager.getDefault()
            }
        } catch (e: Exception) {
            @Suppress("DEPRECATION")
            SmsManager.getDefault()
        }

        return try {
            val parts = smsManager.divideMessage(message)

            // CRITICAL FOR ANDROID 12+ (API 31+):
            // SmsManager requires PendingIntents to be MUTABLE so Android Telephony service
            // can populate result data/PDU and return codes into the broadcast intent.
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }

            if (parts.size > 1) {
                // Multipart SMS
                val sentIntents = ArrayList<PendingIntent>()
                val deliveryIntents = ArrayList<PendingIntent>()

                for (i in parts.indices) {
                    val sentIntent = Intent(context, SmsStatusReceiver::class.java).apply {
                        action = SmsStatusReceiver.ACTION_SMS_SENT
                        setPackage(context.packageName)
                        putExtra(SmsStatusReceiver.EXTRA_MESSAGE_ID, messageId)
                        putExtra(SmsStatusReceiver.EXTRA_RECIPIENT, cleanPhone)
                        putExtra(SmsStatusReceiver.EXTRA_PART_INDEX, i)
                        putExtra(SmsStatusReceiver.EXTRA_TOTAL_PARTS, parts.size)
                    }
                    sentIntents.add(
                        PendingIntent.getBroadcast(
                            context,
                            (messageId.hashCode() + i),
                            sentIntent,
                            flags
                        )
                    )

                    val deliveryIntent = Intent(context, SmsStatusReceiver::class.java).apply {
                        action = SmsStatusReceiver.ACTION_SMS_DELIVERED
                        setPackage(context.packageName)
                        putExtra(SmsStatusReceiver.EXTRA_MESSAGE_ID, messageId)
                        putExtra(SmsStatusReceiver.EXTRA_RECIPIENT, cleanPhone)
                        putExtra(SmsStatusReceiver.EXTRA_PART_INDEX, i)
                        putExtra(SmsStatusReceiver.EXTRA_TOTAL_PARTS, parts.size)
                    }
                    deliveryIntents.add(
                        PendingIntent.getBroadcast(
                            context,
                            (messageId.hashCode() + i + 100000),
                            deliveryIntent,
                            flags
                        )
                    )
                }

                smsManager.sendMultipartTextMessage(
                    cleanPhone,
                    null,
                    parts,
                    sentIntents,
                    deliveryIntents
                )
            } else {
                // Single part SMS
                val sentIntent = Intent(context, SmsStatusReceiver::class.java).apply {
                    action = SmsStatusReceiver.ACTION_SMS_SENT
                    setPackage(context.packageName)
                    putExtra(SmsStatusReceiver.EXTRA_MESSAGE_ID, messageId)
                    putExtra(SmsStatusReceiver.EXTRA_RECIPIENT, cleanPhone)
                    putExtra(SmsStatusReceiver.EXTRA_PART_INDEX, 0)
                    putExtra(SmsStatusReceiver.EXTRA_TOTAL_PARTS, 1)
                }
                val sentPending = PendingIntent.getBroadcast(
                    context,
                    messageId.hashCode(),
                    sentIntent,
                    flags
                )

                val deliveryIntent = Intent(context, SmsStatusReceiver::class.java).apply {
                    action = SmsStatusReceiver.ACTION_SMS_DELIVERED
                    setPackage(context.packageName)
                    putExtra(SmsStatusReceiver.EXTRA_MESSAGE_ID, messageId)
                    putExtra(SmsStatusReceiver.EXTRA_RECIPIENT, cleanPhone)
                    putExtra(SmsStatusReceiver.EXTRA_PART_INDEX, 0)
                    putExtra(SmsStatusReceiver.EXTRA_TOTAL_PARTS, 1)
                }
                val deliveryPending = PendingIntent.getBroadcast(
                    context,
                    messageId.hashCode() + 100000,
                    deliveryIntent,
                    flags
                )

                smsManager.sendTextMessage(
                    cleanPhone,
                    null,
                    message,
                    sentPending,
                    deliveryPending
                )
            }

            mapOf(
                "success" to true,
                "messageId" to messageId,
                "recipient" to cleanPhone,
                "partsCount" to parts.size,
                "status" to "sending"
            )
        } catch (e: SecurityException) {
            mapOf(
                "success" to false,
                "errorCode" to "SMS_PERMISSION_DENIED",
                "errorMessage" to (e.message ?: "Security exception sending SMS.")
            )
        } catch (e: IllegalArgumentException) {
            mapOf(
                "success" to false,
                "errorCode" to "INVALID_ARGUMENTS",
                "errorMessage" to (e.message ?: "Invalid phone number or message arguments.")
            )
        } catch (e: Exception) {
            mapOf(
                "success" to false,
                "errorCode" to "SMS_SEND_FAILED",
                "errorMessage" to (e.message ?: "Native error sending SMS.")
            )
        }
    }
}
