import 'package:equatable/equatable.dart';

class SmsSubscriptionInfo extends Equatable {
  const SmsSubscriptionInfo({
    required this.subscriptionId,
    required this.slotIndex,
    required this.displayName,
    required this.carrierName,
    required this.countryIso,
    this.isEmbedded = false,
  });

  final int subscriptionId;
  final int slotIndex;
  final String displayName;
  final String carrierName;
  final String countryIso;
  final bool isEmbedded;

  factory SmsSubscriptionInfo.fromMap(Map<dynamic, dynamic> map) {
    return SmsSubscriptionInfo(
      subscriptionId: (map['subscriptionId'] as num?)?.toInt() ?? -1,
      slotIndex: (map['slotIndex'] as num?)?.toInt() ?? 0,
      displayName: (map['displayName'] as String?) ?? 'SIM',
      carrierName: (map['carrierName'] as String?) ?? 'Unknown Carrier',
      countryIso: (map['countryIso'] as String?) ?? '',
      isEmbedded: (map['isEmbedded'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'subscriptionId': subscriptionId,
      'slotIndex': slotIndex,
      'displayName': displayName,
      'carrierName': carrierName,
      'countryIso': countryIso,
      'isEmbedded': isEmbedded,
    };
  }

  @override
  List<Object?> get props => [
        subscriptionId,
        slotIndex,
        displayName,
        carrierName,
        countryIso,
        isEmbedded,
      ];
}
