import 'dart:io';

import 'package:flutter/foundation.dart';

StreamDiagnosticReport? _activeReport;

void logMessage(String message) {
  final timestamp = DateTime.now().toUtc().toIso8601String();
  final safeMessage = message.replaceAll(
    RegExp(r'rtmps?://[^\s\x22\x27|]+', caseSensitive: false),
    '[YouTube ingest]',
  );
  final line = '$timestamp $safeMessage';
  debugPrint(line);
  if (safeMessage.startsWith('[FFmpeg') ||
      safeMessage.startsWith('[Stream') ||
      safeMessage.startsWith('[YouTube') ||
      safeMessage.startsWith('[Splash]')) {
    _activeReport?._append(line);
  }
}

/// Writes each diagnostic as it happens so a force-quit leaves a partial report.
class StreamDiagnosticReport {
  StreamDiagnosticReport(this.directory, {required this.appVersion});

  final Directory directory;
  final String appVersion;
  File? _file;

  void start() {
    try {
      directory.createSync(recursive: true);
      final timestamp = DateTime.now().toUtc().toIso8601String().replaceAll(
        ':',
        '-',
      );
      _file = File(
        '${directory.path}${Platform.pathSeparator}stream-$timestamp-$pid.log',
      );
      _activeReport = this;
      logMessage(
        '[Stream] Report started app=$appVersion OS=${Platform.operatingSystem} pid=$pid',
      );
    } on FileSystemException catch (error) {
      debugPrint('Could not create stream report: $error');
    }
  }

  void finish(String status) {
    if (!identical(_activeReport, this)) return;
    logMessage('[Stream] Report finished status=$status');
    _activeReport = null;
    _file = null;
  }

  void _append(String line) {
    try {
      _file?.writeAsStringSync('$line\n', mode: FileMode.append);
    } on FileSystemException catch (error) {
      debugPrint('Could not write stream report: $error');
      _file = null;
    }
  }
}
