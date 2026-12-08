package com.example.sms_mobile_gateway.sms

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat

class SmsPermissionManager {

    companion object {
        const val SMS_PERMISSION_REQUEST_CODE = 4401

        val REQUIRED_PERMISSIONS = arrayOf(
            Manifest.permission.SEND_SMS,
            Manifest.permission.READ_SMS,
            Manifest.permission.RECEIVE_SMS,
            Manifest.permission.READ_PHONE_STATE
        )
    }

    private var pendingPermissionResult: ((Map<String, Any?>) -> Unit)? = null

    fun checkPermissions(context: Context, activity: Activity? = null): Map<String, Any?> {
        val sendSms = getPermissionState(context, activity, Manifest.permission.SEND_SMS)
        val readSms = getPermissionState(context, activity, Manifest.permission.READ_SMS)
        val receiveSms = getPermissionState(context, activity, Manifest.permission.RECEIVE_SMS)
        val readPhoneState = getPermissionState(context, activity, Manifest.permission.READ_PHONE_STATE)

        val allGranted = sendSms == "granted" && readSms == "granted" && receiveSms == "granted"
        val hasPermanentlyDenied = sendSms == "permanentlyDenied" ||
                readSms == "permanentlyDenied" ||
                receiveSms == "permanentlyDenied"

        return mapOf(
            "sendSms" to sendSms,
            "readSms" to readSms,
            "receiveSms" to receiveSms,
            "readPhoneState" to readPhoneState,
            "allGranted" to allGranted,
            "hasPermanentlyDenied" to hasPermanentlyDenied
        )
    }

    private fun getPermissionState(context: Context, activity: Activity?, permission: String): String {
        val check = ContextCompat.checkSelfPermission(context, permission)
        if (check == PackageManager.PERMISSION_GRANTED) {
            return "granted"
        }

        if (activity != null) {
            val shouldShowRationale = ActivityCompat.shouldShowRequestPermissionRationale(activity, permission)
            // If the user previously denied without checking "Don't ask again", shouldShowRationale is true.
            // If the user checked "Don't ask again" or it's restricted, it returns false after a request.
            if (!shouldShowRationale) {
                // If it was requested before and now is false, it's permanently denied
                return "denied"
            }
        }
        return "denied"
    }

    fun requestPermissions(activity: Activity, callback: (Map<String, Any?>) -> Unit) {
        pendingPermissionResult = callback
        ActivityCompat.requestPermissions(
            activity,
            REQUIRED_PERMISSIONS,
            SMS_PERMISSION_REQUEST_CODE
        )
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
        activity: Activity
    ): Boolean {
        if (requestCode != SMS_PERMISSION_REQUEST_CODE) return false

        val result = HashMap<String, Any?>()
        var allGranted = true
        var hasPermanentlyDenied = false

        for (i in permissions.indices) {
            val permission = permissions[i]
            val isGranted = grantResults.getOrNull(i) == PackageManager.PERMISSION_GRANTED
            val state = if (isGranted) {
                "granted"
            } else {
                allGranted = false
                val showRationale = ActivityCompat.shouldShowRequestPermissionRationale(activity, permission)
                if (!showRationale) {
                    hasPermanentlyDenied = true
                    "permanentlyDenied"
                } else {
                    "denied"
                }
            }

            when (permission) {
                Manifest.permission.SEND_SMS -> result["sendSms"] = state
                Manifest.permission.READ_SMS -> result["readSms"] = state
                Manifest.permission.RECEIVE_SMS -> result["receiveSms"] = state
                Manifest.permission.READ_PHONE_STATE -> result["readPhoneState"] = state
            }
        }

        result["allGranted"] = allGranted
        result["hasPermanentlyDenied"] = hasPermanentlyDenied

        pendingPermissionResult?.invoke(result)
        pendingPermissionResult = null
        return true
    }

    fun openAppSettings(context: Context): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.fromParts("package", context.packageName, null)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            context.startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }
}
