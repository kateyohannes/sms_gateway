import 'dart:async';
import 'package:flutter/services.dart';
import 'package:sms_mobile_gateway/models/incoming_sms_event.dart';
import 'package:sms_mobile_gateway/models/sms_device_capability.dart';
import 'package:sms_mobile_gateway/models/sms_permission_status.dart';
import 'package:sms_mobile_gateway/models/sms_send_result.dart';
import 'package:sms_mobile_gateway/models/sms_subscription_info.dart';
import 'package:sms_mobile_gateway/services/sms/sms_service.dart';

class NativeSmsService implements SmsService {
  NativeSmsService({
    MethodChannel? methodChannel,
    EventChannel? incomingEventChannel,
    EventChannel? statusEventChannel,
  })  : _methodChannel = methodChannel ??
            const MethodChannel('com.example.sms_mobile_gateway/sms_methods'),
        _incomingEventChannel = incomingEventChannel ??
            const EventChannel('com.example.sms_mobile_gateway/sms_events'),
        _statusEventChannel = statusEventChannel ??
            const EventChannel('com.example.sms_mobile_gateway/sms_status_events');

  final MethodChannel _methodChannel;
  final EventChannel _incomingEventChannel;
  final EventChannel _statusEventChannel;

  Stream<IncomingSmsEvent>? _incomingStream;
  Stream<SmsSendResult>? _statusStream;

  @override
  Future<SmsPermissionReport> checkPermissions() async {
    try {
      final res = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>('checkSmsPermissions');
      if (res != null) {
        return SmsPermissionReport.fromMap(res);
      }
      return SmsPermissionReport.allDenied();
    } on PlatformException catch (_) {
      return SmsPermissionReport.allDenied();
    } on MissingPluginException catch (_) {
      // Non-Android platforms or mock test environment
      return SmsPermissionReport.allGranted();
    }
  }

  @override
  Future<SmsPermissionReport> requestPermissions() async {
    try {
      final res = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>('requestSmsPermissions');
      if (res != null) {
        return SmsPermissionReport.fromMap(res);
      }
      return SmsPermissionReport.allDenied();
    } on PlatformException catch (_) {
      return SmsPermissionReport.allDenied();
    } on MissingPluginException catch (_) {
      return SmsPermissionReport.allGranted();
    }
  }

  @override
  Future<bool> openAppSettings() async {
    try {
      final res = await _methodChannel.invokeMethod<bool>('openAppSettings');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<SmsDeviceCapability> getDeviceCapability() async {
    try {
      final res = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>('isSmsSupported');
      if (res != null) {
        return SmsDeviceCapability.fromMap(res);
      }
      return const SmsDeviceCapability(
        isSupported: true,
        hasSimCard: true,
        simState: 'SIM_READY',
        isDualSimSupported: false,
        activeSubscriptionCount: 1,
      );
    } catch (_) {
      return const SmsDeviceCapability(
        isSupported: true,
        hasSimCard: true,
        simState: 'SIM_READY',
        isDualSimSupported: false,
        activeSubscriptionCount: 1,
      );
    }
  }

  @override
  Future<List<SmsSubscriptionInfo>> getSubscriptions() async {
    try {
      final res = await _methodChannel.invokeListMethod<Map<dynamic, dynamic>>('getSubscriptions');
      if (res != null) {
        return res.map((m) => SmsSubscriptionInfo.fromMap(m)).toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<SmsSendResult> sendSms({
    required String phoneNumber,
    required String message,
    int? subscriptionId,
    String? messageId,
  }) async {
    try {
      final res = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>('sendSms', {
        'phoneNumber': phoneNumber,
        'message': message,
        'subscriptionId': subscriptionId,
        'messageId': messageId,
      });

      if (res != null) {
        return SmsSendResult.fromMap(res);
      }
      return SmsSendResult(
        success: false,
        messageId: messageId ?? '',
        recipient: phoneNumber,
        status: SmsDeliveryStatus.failed,
        errorMessage: 'Empty response from native SMS manager',
      );
    } on PlatformException catch (e) {
      return SmsSendResult(
        success: false,
        messageId: messageId ?? '',
        recipient: phoneNumber,
        status: SmsDeliveryStatus.failed,
        errorCode: e.code,
        errorMessage: e.message,
      );
    } catch (e) {
      return SmsSendResult(
        success: false,
        messageId: messageId ?? '',
        recipient: phoneNumber,
        status: SmsDeliveryStatus.failed,
        errorMessage: e.toString(),
      );
    }
  }

  @override
  Future<List<IncomingSmsEvent>> getBufferedIncomingMessages() async {
    try {
      final res = await _methodChannel.invokeListMethod<Map<dynamic, dynamic>>('getBufferedIncomingMessages');
      if (res != null) {
        return res.map((m) => IncomingSmsEvent.fromMap(m)).toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> clearMessageBuffer() async {
    try {
      await _methodChannel.invokeMethod<bool>('clearMessageBuffer');
    } catch (_) {}
  }

  @override
  Future<Map<String, dynamic>> getHardwareDiagnostics() async {
    try {
      final res = await _methodChannel.invokeMapMethod<String, dynamic>('getHardwareDiagnostics');
      return res ?? {};
    } catch (_) {
      return {};
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getDeviceSmsMessages({int limit = 100}) async {
    try {
      final res = await _methodChannel.invokeListMethod<Map<dynamic, dynamic>>(
        'getDeviceSmsMessages',
        {'limit': limit},
      );
      if (res != null) {
        return res.map((item) => Map<String, dynamic>.from(item)).toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<bool> savePersistentConfig(String configJson) async {
    try {
      final res = await _methodChannel.invokeMethod<bool>(
        'savePersistentConfig',
        {'configJson': configJson},
      );
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> getPersistentConfig() async {
    try {
      return await _methodChannel.invokeMethod<String>('getPersistentConfig');
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<IncomingSmsEvent> get incomingSmsStream {
    _incomingStream ??= _incomingEventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map<dynamic, dynamic>)
        .map((event) => IncomingSmsEvent.fromMap(event as Map<dynamic, dynamic>))
        .handleError((_) {});
    return _incomingStream!;
  }

  @override
  Stream<SmsSendResult> get smsStatusStream {
    _statusStream ??= _statusEventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map<dynamic, dynamic>)
        .map((event) => SmsSendResult.fromMap(event as Map<dynamic, dynamic>))
        .handleError((_) {});
    return _statusStream!;
  }
}
