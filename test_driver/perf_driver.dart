import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart' as driver;
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() {
  return integrationDriver(
    responseDataCallback: (Map<String, dynamic>? data) async {
      if (data == null) {
        return;
      }
      final outDir = Directory('build/qa_perf');
      await outDir.create(recursive: true);

      final summaryReport = <String, dynamic>{};
      for (final entry in data.entries) {
        final key = entry.key;
        final value = entry.value;
        if (value is Map<String, dynamic> && value.containsKey('traceEvents')) {
          final timeline = driver.Timeline.fromJson(value);
          final summary = driver.TimelineSummary.summarize(timeline);
          await summary.writeTimelineToFile(
            key,
            destinationDirectory: outDir.path,
            pretty: true,
          );
          summaryReport[key] = summary.summaryJson;
        } else {
          summaryReport[key] = value;
        }
      }

      final reportFile = File('${outDir.path}/perf_summary.json');
      await reportFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(summaryReport),
      );
      stdout.writeln('QA_PERF_SUMMARY_PATH=${reportFile.path}');
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(summaryReport));
    },
  );
}
