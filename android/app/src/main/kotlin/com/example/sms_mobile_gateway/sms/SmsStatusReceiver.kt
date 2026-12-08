package com.example.sms_mobile_gateway.sms

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.telephony.SmsManager

class SmsStatusReceiver : BroadcastReceiver() {

    companion object {
        const val ACTION_SMS_SENT = "com.example.sms_mobile_gateway.SMS_SENT"
        const val ACTION_SMS_DELIVERED = "com.example.sms_mobile_gateway.SMS_DELIVERED"

        const val EXTRA_MESSAGE_ID = "extra_message_id"
        const val EXTRA_RECIPIENT = "extra_recipient"
        const val EXTRA_PART_INDEX = "extra_part_index"
        const val EXTRA_TOTAL_PARTS = "extra_total_parts"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        val messageId = intent.getStringExtra(EXTRA_MESSAGE_ID) ?: ""
        val recipient = intent.getStringExtra(EXTRA_RECIPIENT) ?: ""
        val partIndex = intent.getIntExtra(EXTRA_PART_INDEX, 0)
        val totalParts = intent.getIntExtra(EXTRA_TOTAL_PARTS, 1)

        val resultCode = resultCode
        val timestamp = System.currentTimeMillis()

        if (action == ACTION_SMS_SENT) {
            val isSuccess = resultCode == Activity.RESULT_OK
            val errorCode = if (isSuccess) null else mapSentErrorCode(resultCode)
            val errorMessage = if (isSuccess) null else mapSentErrorMessage(resultCode)

            val statusEvent = mapOf(
                "messageId" to messageId,
                "recipient" to recipient,
                "status" to if (isSuccess) "sent" else "failed",
                "partIndex" to partIndex,
                "totalParts" to totalParts,
                "timestamp" to timestamp,
                "errorCode" to errorCode,
                "errorMessage" to errorMessage
            )
            SmsMessageBuffer.addStatusEvent(statusEvent)

        } else if (action == ACTION_SMS_DELIVERED) {
            val isDelivered = resultCode == Activity.RESULT_OK

            val statusEvent = mapOf(
                "messageId" to messageId,
                "recipient" to recipient,
                "status" to if (isDelivered) "delivered" else "delivery_failed",
                "partIndex" to partIndex,
                "totalParts" to totalParts,
                "timestamp" to timestamp,
                "errorCode" to if (isDelivered) null else "SMS_DELIVERY_REJECTED",
                "errorMessage" to if (isDelivered) null else "Carrier or handset rejected SMS delivery"
            )
            SmsMessageBuffer.addStatusEvent(statusEvent)
        }
    }

    private fun mapSentErrorCode(resultCode: Int): String {
        return when (resultCode) {
            SmsManager.RESULT_ERROR_GENERIC_FAILURE -> "GENERIC_FAILURE"
            SmsManager.RESULT_ERROR_RADIO_OFF -> "RADIO_OFF"
            SmsManager.RESULT_ERROR_NULL_PDU -> "NULL_PDU"
            SmsManager.RESULT_ERROR_NO_SERVICE -> "NO_SERVICE"
            SmsManager.RESULT_ERROR_LIMIT_EXCEEDED -> "LIMIT_EXCEEDED"
            SmsManager.RESULT_ERROR_FDN_CHECK_FAILURE -> "FDN_CHECK_FAILURE"
            else -> "ERROR_CODE_$resultCode"
        }
    }

    private fun mapSentErrorMessage(resultCode: Int): String {
        return when (resultCode) {
            SmsManager.RESULT_ERROR_GENERIC_FAILURE -> "Generic cellular modem failure"
            SmsManager.RESULT_ERROR_RADIO_OFF -> "Cellular radio is disabled or airplane mode is active"
            SmsManager.RESULT_ERROR_NULL_PDU -> "Null PDU received from carrier layer"
            SmsManager.RESULT_ERROR_NO_SERVICE -> "No cellular network service available"
            SmsManager.RESULT_ERROR_LIMIT_EXCEEDED -> "SMS rate limit exceeded on this device"
            SmsManager.RESULT_ERROR_FDN_CHECK_FAILURE -> "Fixed Dialing Number (FDN) check failed"
            else -> "SMS transmission failed with code $resultCode"
        }
    }
}
