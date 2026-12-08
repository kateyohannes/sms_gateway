package com.example.sms_mobile_gateway.sms

import android.app.Activity
import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

class SmsFlutterPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    companion object {
        const val METHOD_CHANNEL_NAME = "com.example.sms_mobile_gateway/sms_methods"
        const val INCOMING_EVENT_CHANNEL_NAME = "com.example.sms_mobile_gateway/sms_events"
        const val STATUS_EVENT_CHANNEL_NAME = "com.example.sms_mobile_gateway/sms_status_events"
    }

    private lateinit var methodChannel: MethodChannel
    private lateinit var incomingEventChannel: EventChannel
    private lateinit var statusEventChannel: EventChannel

    private var context: Context? = null
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null

    private val permissionManager = SmsPermissionManager()
    private val subscriptionManager = SmsSubscriptionManager()
    private val smsManagerBridge = SmsManagerBridge()
    private val hardwareManager = DeviceHardwareManager()
    private val smsReader = DeviceSmsReader()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext

        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL_NAME)
        methodChannel.setMethodCallHandler(this)

        incomingEventChannel = EventChannel(binding.binaryMessenger, INCOMING_EVENT_CHANNEL_NAME)
        incomingEventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                SmsMessageBuffer.incomingEventSink = events
            }

            override fun onCancel(arguments: Any?) {
                SmsMessageBuffer.incomingEventSink = null
            }
        })

        statusEventChannel = EventChannel(binding.binaryMessenger, STATUS_EVENT_CHANNEL_NAME)
        statusEventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                SmsMessageBuffer.statusEventSink = events
            }

            override fun onCancel(arguments: Any?) {
                SmsMessageBuffer.statusEventSink = null
            }
        })
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        incomingEventChannel.setStreamHandler(null)
        statusEventChannel.setStreamHandler(null)
        context = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val currentContext = context ?: run {
            result.error("NO_CONTEXT", "Android Context is unavailable", null)
            return
        }

        when (call.method) {
            "checkSmsPermissions" -> {
                val report = permissionManager.checkPermissions(currentContext, activity)
                result.success(report)
            }

            "requestSmsPermissions" -> {
                val currentActivity = activity
                if (currentActivity == null) {
                    result.error("NO_ACTIVITY", "Cannot request permissions without foreground Activity", null)
                    return
                }
                permissionManager.requestPermissions(currentActivity) { report ->
                    result.success(report)
                }
            }

            "openAppSettings" -> {
                val opened = permissionManager.openAppSettings(currentContext)
                result.success(opened)
            }

            "isSmsSupported" -> {
                val capability = subscriptionManager.isSmsSupported(currentContext)
                result.success(capability)
            }

            "getSubscriptions" -> {
                val subscriptions = subscriptionManager.getSubscriptions(currentContext)
                result.success(subscriptions)
            }

            "sendSms" -> {
                val phone = call.argument<String>("phoneNumber")
                val message = call.argument<String>("message")
                val subId = call.argument<Int?>("subscriptionId")
                val messageId = call.argument<String?>("messageId")

                if (phone == null || message == null) {
                    result.error("INVALID_ARGUMENTS", "phoneNumber and message are required", null)
                    return
                }

                val sendResult = smsManagerBridge.sendSms(
                    context = currentContext,
                    phoneNumber = phone,
                    message = message,
                    subscriptionId = subId,
                    customMessageId = messageId
                )
                result.success(sendResult)
            }

            "getHardwareDiagnostics" -> {
                val diag = hardwareManager.getHardwareDiagnostics(currentContext)
                result.success(diag)
            }

            "getDeviceSmsMessages" -> {
                val limit = call.argument<Int>("limit") ?: 100
                val messages = smsReader.getDeviceMessages(currentContext, limit)
                result.success(messages)
            }

            "savePersistentConfig" -> {
                val configJson = call.argument<String>("configJson")
                val prefs = currentContext.getSharedPreferences("sms_gateway_prefs", Context.MODE_PRIVATE)
                prefs.edit().putString("gateway_config_json", configJson).apply()
                result.success(true)
            }

            "getPersistentConfig" -> {
                val prefs = currentContext.getSharedPreferences("sms_gateway_prefs", Context.MODE_PRIVATE)
                val configJson = prefs.getString("gateway_config_json", null)
                result.success(configJson)
            }

            "getBufferedIncomingMessages" -> {
                val buffered = SmsMessageBuffer.getBufferedIncoming()
                result.success(buffered)
            }

            "clearMessageBuffer" -> {
                SmsMessageBuffer.clearIncomingBuffer()
                result.success(true)
            }

            else -> {
                result.notImplemented()
            }
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activity = null
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activity = null
        activityBinding = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ): Boolean {
        val currentActivity = activity ?: return false
        return permissionManager.onRequestPermissionsResult(
            requestCode,
            permissions,
            grantResults,
            currentActivity
        )
    }
}
