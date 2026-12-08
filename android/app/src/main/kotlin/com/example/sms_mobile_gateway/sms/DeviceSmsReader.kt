package com.example.sms_mobile_gateway.sms

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.provider.Telephony
import androidx.core.content.ContextCompat

class DeviceSmsReader {

    fun getDeviceMessages(context: Context, limit: Int = 100): List<Map<String, Any?>> {
        val list = mutableListOf<Map<String, Any?>>()
        val hasPermission = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.READ_SMS
        ) == PackageManager.PERMISSION_GRANTED

        if (!hasPermission) {
            return list
        }

        try {
            val uri: Uri = Telephony.Sms.CONTENT_URI
            val projection = arrayOf(
                Telephony.Sms._ID,
                Telephony.Sms.ADDRESS,
                Telephony.Sms.BODY,
                Telephony.Sms.DATE,
                Telephony.Sms.TYPE,
                Telephony.Sms.STATUS,
                Telephony.Sms.SUBSCRIPTION_ID,
                Telephony.Sms.READ
            )
            val sortOrder = "${Telephony.Sms.DATE} DESC LIMIT $limit"

            val cursor: Cursor? = context.contentResolver.query(
                uri,
                projection,
                null,
                null,
                sortOrder
            )

            cursor?.use { c ->
                val idIdx = c.getColumnIndex(Telephony.Sms._ID)
                val addrIdx = c.getColumnIndex(Telephony.Sms.ADDRESS)
                val bodyIdx = c.getColumnIndex(Telephony.Sms.BODY)
                val dateIdx = c.getColumnIndex(Telephony.Sms.DATE)
                val typeIdx = c.getColumnIndex(Telephony.Sms.TYPE)
                val statusIdx = c.getColumnIndex(Telephony.Sms.STATUS)
                val subIdx = c.getColumnIndex(Telephony.Sms.SUBSCRIPTION_ID)

                while (c.moveToNext()) {
                    val id = if (idIdx >= 0) c.getString(idIdx) else ""
                    val address = if (addrIdx >= 0) c.getString(addrIdx) ?: "Unknown" else "Unknown"
                    val body = if (bodyIdx >= 0) c.getString(bodyIdx) ?: "" else ""
                    val date = if (dateIdx >= 0) c.getLong(dateIdx) else System.currentTimeMillis()
                    val type = if (typeIdx >= 0) c.getInt(typeIdx) else Telephony.Sms.MESSAGE_TYPE_INBOX
                    val status = if (statusIdx >= 0) c.getInt(statusIdx) else -1
                    val subId = if (subIdx >= 0) c.getInt(subIdx) else -1

                    val isInbox = type == Telephony.Sms.MESSAGE_TYPE_INBOX
                    val isSent = type == Telephony.Sms.MESSAGE_TYPE_SENT
                    val isFailed = type == Telephony.Sms.MESSAGE_TYPE_FAILED ||
                            type == Telephony.Sms.MESSAGE_TYPE_OUTBOX && status == Telephony.Sms.STATUS_FAILED

                    val statusStr = when {
                        isFailed -> "FAILED"
                        isSent -> "DELIVERED"
                        isInbox -> "RECEIVED"
                        else -> "DELIVERED"
                    }

                    list.add(
                        mapOf(
                            "id" to "sms_$id",
                            "address" to address,
                            "body" to body,
                            "dateMillis" to date,
                            "isIncoming" to isInbox,
                            "type" to type,
                            "status" to statusStr,
                            "subscriptionId" to subId
                        )
                    )
                }
            }
        } catch (_: Exception) {
            // Permission or querying exception
        }

        return list
    }
}
