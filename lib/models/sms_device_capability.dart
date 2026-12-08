import 'package:equatable/equatable.dart';
import 'package:sms_mobile_gateway/models/sms_subscription_info.dart';

class SmsDeviceCapability extends Equatable {
  const SmsDeviceCapability({
    required this.isSupported,
    required this.hasSimCard,
    required this.simState,
    required this.isDualSimSupported,
    required this.activeSubscriptionCount,
    this.subscriptions = const [],
  });

  final bool isSupported;
  final bool hasSimCard;
  final String simState;
  final bool isDualSimSupported;
  final int activeSubscriptionCount;
  final List<SmsSubscriptionInfo> subscriptions;

  factory SmsDeviceCapability.fromMap(Map<dynamic, dynamic> map) {
    final subsRaw = map['subscriptions'] as List<dynamic>? ?? [];
    final subs = subsRaw
        .whereType<Map<dynamic, dynamic>>()
        .map((m) => SmsSubscriptionInfo.fromMap(m))
        .toList();

    return SmsDeviceCapability(
      isSupported: (map['isSupported'] as bool?) ?? false,
      hasSimCard: (map['hasSimCard'] as bool?) ?? false,
      simState: (map['simState'] as String?) ?? 'UNKNOWN',
      isDualSimSupported: (map['isDualSimSupported'] as bool?) ?? false,
      activeSubscriptionCount: (map['activeSubscriptionCount'] as num?)?.toInt() ?? subs.length,
      subscriptions: subs,
    );
  }

  @override
  List<Object?> get props => [
        isSupported,
        hasSimCard,
        simState,
        isDualSimSupported,
        activeSubscriptionCount,
        subscriptions,
      ];
}
