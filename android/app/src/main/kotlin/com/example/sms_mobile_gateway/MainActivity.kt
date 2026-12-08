package com.example.sms_mobile_gateway

import android.content.Context
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        GatewayForegroundService.start(this)
    }

    // Reuse the process-level engine (which already has SmsFlutterPlugin) so closing the UI doesn't stop the gateway.
    override fun provideFlutterEngine(context: Context): FlutterEngine = GatewayEngine.ensure(context)

    override fun shouldDestroyEngineWithHost(): Boolean = false
}
