import 'package:equatable/equatable.dart';

class GatewayMetrics extends Equatable {
  const GatewayMetrics({
    required this.smsSentToday,
    required this.smsSentGrowth,
    required this.deliveryRate,
    required this.throughput,
    required this.throughputUnit,
    required this.isOnline,
    required this.statusText,
    this.activeSimCount = 1,
    this.totalSimCount = 2,
    this.queuedCount = 3,
    this.failedCount = 14,
    this.uptime = '99.98%',
    this.averageLatency = '740ms',
  });

  final int smsSentToday;
  final String smsSentGrowth;
  final double deliveryRate; // e.g. 98.7
  final double throughput; // e.g. 1.8
  final String throughputUnit;
  final bool isOnline;
  final String statusText;
  final int activeSimCount;
  final int totalSimCount;
  final int queuedCount;
  final int failedCount;
  final String uptime;
  final String averageLatency;

  @override
  List<Object?> get props => [
        smsSentToday,
        smsSentGrowth,
        deliveryRate,
        throughput,
        throughputUnit,
        isOnline,
        statusText,
        activeSimCount,
        totalSimCount,
        queuedCount,
        failedCount,
        uptime,
        averageLatency,
      ];

  GatewayMetrics copyWith({
    int? smsSentToday,
    String? smsSentGrowth,
    double? deliveryRate,
    double? throughput,
    String? throughputUnit,
    bool? isOnline,
    String? statusText,
    int? activeSimCount,
    int? totalSimCount,
    int? queuedCount,
    int? failedCount,
    String? uptime,
    String? averageLatency,
  }) {
    return GatewayMetrics(
      smsSentToday: smsSentToday ?? this.smsSentToday,
      smsSentGrowth: smsSentGrowth ?? this.smsSentGrowth,
      deliveryRate: deliveryRate ?? this.deliveryRate,
      throughput: throughput ?? this.throughput,
      throughputUnit: throughputUnit ?? this.throughputUnit,
      isOnline: isOnline ?? this.isOnline,
      statusText: statusText ?? this.statusText,
      activeSimCount: activeSimCount ?? this.activeSimCount,
      totalSimCount: totalSimCount ?? this.totalSimCount,
      queuedCount: queuedCount ?? this.queuedCount,
      failedCount: failedCount ?? this.failedCount,
      uptime: uptime ?? this.uptime,
      averageLatency: averageLatency ?? this.averageLatency,
    );
  }
}
