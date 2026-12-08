package com.example.sms_mobile_gateway.sms

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.SubscriptionInfo
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import androidx.core.content.ContextCompat

class SmsSubscriptionManager {

    fun isSmsSupported(context: Context): Map<String, Any?> {
        val packageManager = context.packageManager
        val hasTelephony = packageManager.hasSystemFeature(PackageManager.FEATURE_TELEPHONY)

        val telephonyManager = context.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        val simState = telephonyManager?.simState ?: TelephonyManager.SIM_STATE_UNKNOWN

        val hasSim = simState == TelephonyManager.SIM_STATE_READY ||
                simState == TelephonyManager.SIM_STATE_PIN_REQUIRED ||
                simState == TelephonyManager.SIM_STATE_PUK_REQUIRED ||
                simState == TelephonyManager.SIM_STATE_NETWORK_LOCKED

        val isDualSim = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            telephonyManager?.activeModemCount ?: 1 > 1
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            telephonyManager?.phoneCount ?: 1 > 1
        } else {
            false
        }

        val subscriptions = getSubscriptions(context)

        return mapOf(
            "isSupported" to hasTelephony,
            "hasSimCard" to (hasSim || subscriptions.isNotEmpty()),
            "simState" to resolveSimStateString(simState),
            "isDualSimSupported" to isDualSim,
            "activeSubscriptionCount" to subscriptions.size,
            "subscriptions" to subscriptions
        )
    }

    fun getSubscriptions(context: Context): List<Map<String, Any?>> {
        val list = mutableListOf<Map<String, Any?>>()
        val hasPermission = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.READ_PHONE_STATE
        ) == PackageManager.PERMISSION_GRANTED

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1 && hasPermission) {
            try {
                val subscriptionManager = context.getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as? SubscriptionManager
                val activeList: List<SubscriptionInfo>? = subscriptionManager?.activeSubscriptionInfoList

                if (activeList != null) {
                    for (info in activeList) {
                        list.add(
                            mapOf(
                                "subscriptionId" to info.subscriptionId,
                                "slotIndex" to info.simSlotIndex,
                                "displayName" to (info.displayName?.toString() ?: "SIM ${info.simSlotIndex + 1}"),
                                "carrierName" to (info.carrierName?.toString() ?: "Cellular Carrier"),
                                "countryIso" to (info.countryIso ?: ""),
                                "isEmbedded" to (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.isEmbedded else false)
                            )
                        )
                    }
                }
            } catch (e: SecurityException) {
                // Permission was not granted or restricted
            } catch (e: Exception) {
                // Fallback
            }
        }

        // If list is empty but device has telephony, provide a fallback default slot
        if (list.isEmpty()) {
            val telephonyManager = context.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
            val networkOperatorName = telephonyManager?.networkOperatorName
            val carrier = if (!networkOperatorName.isNullOrEmpty()) networkOperatorName else "Default SIM"
            
            list.add(
                mapOf(
                    "subscriptionId" to -1,
                    "slotIndex" to 0,
                    "displayName" to "SIM 1",
                    "carrierName" to carrier,
                    "countryIso" to (telephonyManager?.networkCountryIso ?: ""),
                    "isEmbedded" to false
                )
            )
        }

        return list
    }

    private fun resolveSimStateString(state: Int): String {
        return when (state) {
            TelephonyManager.SIM_STATE_ABSENT -> "SIM_ABSENT"
            TelephonyManager.SIM_STATE_PIN_REQUIRED -> "PIN_REQUIRED"
            TelephonyManager.SIM_STATE_PUK_REQUIRED -> "PUK_REQUIRED"
            TelephonyManager.SIM_STATE_NETWORK_LOCKED -> "NETWORK_LOCKED"
            TelephonyManager.SIM_STATE_READY -> "SIM_READY"
            TelephonyManager.SIM_STATE_NOT_READY -> "SIM_NOT_READY"
            TelephonyManager.SIM_STATE_PERM_DISABLED -> "PERM_DISABLED"
            TelephonyManager.SIM_STATE_CARD_IO_ERROR -> "CARD_IO_ERROR"
            TelephonyManager.SIM_STATE_CARD_RESTRICTED -> "CARD_RESTRICTED"
            else -> "UNKNOWN"
        }
    }
}
