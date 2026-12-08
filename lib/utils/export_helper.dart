import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:sms_mobile_gateway/models/log_entry.dart';
import 'package:sms_mobile_gateway/models/sms_message.dart';

class ExportHelper {
  static String exportSmsToCsv(List<SmsMessage> messages) {
    final buffer = StringBuffer();
    buffer.writeln('ID,Recipient,Status,SIM,Timestamp,ModemLatency,Priority,Body');

    for (final m in messages) {
      final safeBody = '"${m.body.replaceAll('"', '""')}"';
      final safeRecipient = '"${(m.fullRecipient ?? m.recipient).replaceAll('"', '""')}"';
      final safeSim = '"${m.simUsed.replaceAll('"', '""')}"';

      buffer.writeln(
        '${m.id},$safeRecipient,${m.status.label},$safeSim,${m.timestamp},${m.modemLatency},${m.priority},$safeBody',
      );
    }

    return buffer.toString();
  }

  static String exportSmsToJson(List<SmsMessage> messages) {
    final list = messages.map((m) {
      return {
        'id': m.id,
        'recipient': m.fullRecipient ?? m.recipient,
        'body': m.body,
        'status': m.status.label,
        'sim': m.simUsed,
        'timestamp': m.timestamp,
        'latency': m.modemLatency,
        'priority': m.priority,
        'errorCode': m.errorCode,
      };
    }).toList();

    return const JsonEncoder.withIndent('  ').convert(list);
  }

  static String exportLogsToText(List<LogEntry> logs) {
    final buffer = StringBuffer();
    for (final l in logs) {
      buffer.writeln('[${l.timestamp}] [${l.level.name.toUpperCase()}] ${l.message}');
    }
    return buffer.toString();
  }

  static Future<void> copyToClipboard(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }
}
