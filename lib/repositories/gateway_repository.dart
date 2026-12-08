import 'package:sms_mobile_gateway/models/api_request.dart';
import 'package:sms_mobile_gateway/models/gateway_metrics.dart';
import 'package:sms_mobile_gateway/models/hardware_status.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';

abstract class GatewayRepository {
  Stream<GatewayMetrics> watchMetrics();
  Future<GatewayMetrics> getMetrics();
  
  Stream<List<LogEntry>> watchLogs({LogLevel? filter});
  Future<List<LogEntry>> getLogs({LogLevel? filter});
  Future<void> clearLogs();
  Future<String> executeTerminalCommand(String command);

  Stream<List<ApiRequestItem>> watchRequests();
  Future<List<ApiRequestItem>> getRequests();
  Future<ApiRequestItem?> getRequestById(String id);
  Future<ApiRequestItem> triggerTestRequest({
    required String recipient,
    required String message,
    required String sim,
  });

  Future<void> recordLog({
    required LogLevel level,
    required String message,
    bool isError = false,
  }) async {}

  Future<void> recordApiRequest(ApiRequestItem item) async {}

  Future<HardwareErrorEvent> getHardwareError(String id);
  Future<HardwareDiagnostics> runHardwareDiagnostics();
  Future<bool> resetModemSlot(int slotNumber);
}
