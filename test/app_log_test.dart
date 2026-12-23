import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamer_reboot/services/app_log.dart';

void main() {
  test('diagnostic messages include a UTC timestamp', () {
    final originalDebugPrint = debugPrint;
    String? output;
    debugPrint = (message, {wrapWidth}) => output = message;
    addTearDown(() => debugPrint = originalDebugPrint);

    logMessage('[Test] message');

    expect(
      output,
      matches(
        RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d+Z \[Test\] message$'),
      ),
    );
  });

  test('stream reports are readable during capture and redact ingest URLs', () {
    final directory = Directory.systemTemp.createTempSync('stream-report-test');
    final report = StreamDiagnosticReport(directory, appVersion: 'test');
    addTearDown(() {
      report.finish('test cleanup');
      directory.deleteSync(recursive: true);
    });

    report.start();
    logMessage('[Stream health] rss=123MiB videoFrames=150');
    logMessage('[FFmpeg] Failed to open rtmps://example.invalid/live/secret');
    final file = directory.listSync().single as File;
    final partial = file.readAsStringSync();
    expect(partial, contains('rss=123MiB'));
    expect(partial, contains('[YouTube ingest]'));
    expect(partial, isNot(contains('secret')));
    expect(partial, isNot(contains('Report finished')));

    report.finish('stop failed');
    logMessage('[FFmpeg] Message after the report closed');
    final finished = file.readAsStringSync();
    expect(finished, contains('Report finished status=stop failed'));
    expect(finished, isNot(contains('Message after')));
  });
}
