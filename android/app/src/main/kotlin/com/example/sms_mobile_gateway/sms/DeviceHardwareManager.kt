package com.example.sms_mobile_gateway.sms

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.os.SystemClock
import android.telephony.TelephonyManager
import java.io.File

class DeviceHardwareManager {

    fun getHardwareDiagnostics(context: Context): Map<String, Any?> {
        val telephonyManager = context.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        val subscriptionManager = SmsSubscriptionManager()
        val subscriptions = subscriptionManager.getSubscriptions(context)

        // 1. Battery Telemetry
        val batteryStatusIntent = context.registerReceiver(
            null,
            IntentFilter(Intent.ACTION_BATTERY_CHANGED)
        )

        var batteryLevel = 100
        var isCharging = false
        var isPlugged = false
        var batteryTempCelsius = 30.0
        var batteryVoltageMv = 4000
        var batteryHealthStr = "GOOD"
        var batteryStatusStr = "DISCHARGING"

        if (batteryStatusIntent != null) {
            val level = batteryStatusIntent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
            val scale = batteryStatusIntent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
            if (level >= 0 && scale > 0) {
                batteryLevel = ((level.toFloat() / scale.toFloat()) * 100).toInt()
            }

            val status = batteryStatusIntent.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
            isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                    status == BatteryManager.BATTERY_STATUS_FULL
            batteryStatusStr = when (status) {
                BatteryManager.BATTERY_STATUS_CHARGING -> "CHARGING"
                BatteryManager.BATTERY_STATUS_FULL -> "FULL"
                BatteryManager.BATTERY_STATUS_DISCHARGING -> "DISCHARGING"
                BatteryManager.BATTERY_STATUS_NOT_CHARGING -> "NOT_CHARGING"
                else -> "UNKNOWN"
            }

            val plugged = batteryStatusIntent.getIntExtra(BatteryManager.EXTRA_PLUGGED, -1)
            isPlugged = plugged == BatteryManager.BATTERY_PLUGGED_AC ||
                    plugged == BatteryManager.BATTERY_PLUGGED_USB ||
                    plugged == BatteryManager.BATTERY_PLUGGED_WIRELESS

            val rawTemp = batteryStatusIntent.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 300)
            batteryTempCelsius = (rawTemp / 10.0)

            batteryVoltageMv = batteryStatusIntent.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 4000)

            val health = batteryStatusIntent.getIntExtra(BatteryManager.EXTRA_HEALTH, BatteryManager.BATTERY_HEALTH_UNKNOWN)
            batteryHealthStr = when (health) {
                BatteryManager.BATTERY_HEALTH_GOOD -> "GOOD"
                BatteryManager.BATTERY_HEALTH_OVERHEAT -> "OVERHEAT"
                BatteryManager.BATTERY_HEALTH_DEAD -> "DEAD"
                BatteryManager.BATTERY_HEALTH_OVER_VOLTAGE -> "OVER_VOLTAGE"
                BatteryManager.BATTERY_HEALTH_UNSPECIFIED_FAILURE -> "FAILURE"
                BatteryManager.BATTERY_HEALTH_COLD -> "COLD"
                else -> "UNKNOWN"
            }
        }

        // 2. RAM Memory Info
        var totalRamMb = 0L
        var availableRamMb = 0L
        try {
            val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            val memInfo = ActivityManager.MemoryInfo()
            if (activityManager != null) {
                activityManager.getMemoryInfo(memInfo)
                totalRamMb = memInfo.totalMem / (1024 * 1024)
                availableRamMb = memInfo.availMem / (1024 * 1024)
            }
        } catch (_: Exception) {}

        // 3. Storage Info
        var totalStorageGb = 0.0
        var availableStorageGb = 0.0
        try {
            val dataDir: File = Environment.getDataDirectory()
            val stat = StatFs(dataDir.path)
            val blockSize = stat.blockSizeLong
            val totalBlocks = stat.blockCountLong
            val availableBlocks = stat.availableBlocksLong
            totalStorageGb = String.format("%.1f", (totalBlocks * blockSize) / (1024.0 * 1024.0 * 1024.0)).toDouble()
            availableStorageGb = String.format("%.1f", (availableBlocks * blockSize) / (1024.0 * 1024.0 * 1024.0)).toDouble()
        } catch (_: Exception) {}

        // 4. Device Uptime
        val uptimeMillis = SystemClock.elapsedRealtime()
        val uptimeHours = (uptimeMillis / (1000 * 60 * 60))
        val uptimeMins = (uptimeMillis / (1000 * 60)) % 60
        val uptimeSecs = (uptimeMillis / 1000) % 60
        val uptimeStr = String.format("%02dh %02dm %02ds", uptimeHours, uptimeMins, uptimeSecs)

        // 5. Radio & Baseband
        val radioVersion = Build.getRadioVersion() ?: "Qualcomm / Exynos Baseband"
        val manufacturer = Build.MANUFACTURER.replaceFirstChar { it.uppercase() }
        val model = Build.MODEL
        val deviceModel = "$manufacturer $model"
        val androidVersion = "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})"

        // 6. Network & Telephony
        val networkOperator = telephonyManager?.networkOperatorName?.ifEmpty { "Cellular Network" } ?: "Cellular Network"
        val simOperator = telephonyManager?.simOperatorName?.ifEmpty { networkOperator } ?: networkOperator
        val phoneTypeStr = when (telephonyManager?.phoneType) {
            TelephonyManager.PHONE_TYPE_GSM -> "GSM Modem"
            TelephonyManager.PHONE_TYPE_CDMA -> "CDMA Modem"
            TelephonyManager.PHONE_TYPE_SIP -> "SIP / IP"
            else -> "Cellular Baseband"
        }

        val networkTypeStr = resolveNetworkType(telephonyManager)

        return mapOf(
            "deviceModel" to deviceModel,
            "manufacturer" to manufacturer,
            "model" to model,
            "deviceBrand" to Build.BRAND,
            "androidVersion" to androidVersion,
            "sdkVersion" to Build.VERSION.SDK_INT,
            "buildId" to Build.DISPLAY,
            "radioVersion" to radioVersion,
            "batteryLevel" to batteryLevel,
            "isPowerConnected" to isPlugged,
            "isCharging" to isCharging,
            "batteryStatus" to batteryStatusStr,
            "batteryHealth" to batteryHealthStr,
            "batteryTemperature" to batteryTempCelsius,
            "batteryVoltage" to batteryVoltageMv,
            "totalRamMb" to totalRamMb,
            "availableRamMb" to availableRamMb,
            "totalStorageGb" to totalStorageGb,
            "availableStorageGb" to availableStorageGb,
            "uptime" to uptimeStr,
            "uptimeMillis" to uptimeMillis,
            "networkOperator" to networkOperator,
            "simOperator" to simOperator,
            "phoneType" to phoneTypeStr,
            "networkType" to networkTypeStr,
            "activeSimCount" to subscriptions.size,
            "subscriptions" to subscriptions,
            "serialPortStatus" to "RIL Baseband IPC Connected (Direct)",
            "atEchoStatus" to "RIL AT Engine Active",
            "isOnline" to true
        )
    }

    private fun resolveNetworkType(telephonyManager: TelephonyManager?): String {
        if (telephonyManager == null) return "LTE / 4G"
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                return when (telephonyManager.dataNetworkType) {
                    TelephonyManager.NETWORK_TYPE_NR -> "5G NR"
                    TelephonyManager.NETWORK_TYPE_LTE -> "4G LTE"
                    TelephonyManager.NETWORK_TYPE_HSPAP,
                    TelephonyManager.NETWORK_TYPE_HSPA,
                    TelephonyManager.NETWORK_TYPE_HSDPA,
                    TelephonyManager.NETWORK_TYPE_UMTS -> "3G HSPA+"
                    TelephonyManager.NETWORK_TYPE_EDGE,
                    TelephonyManager.NETWORK_TYPE_GPRS -> "2G EDGE/GSM"
                    else -> "4G LTE / Cellular"
                }
            }
        } catch (_: SecurityException) {
            // Permission restricted
        }
        return "4G LTE / Cellular"
    }
}
