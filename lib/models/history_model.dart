import 'vital_model.dart';

enum HistoryMetricKey {
  heartRate,
  bloodOxygen,
  bloodPressure,
  temperature,
  bloodGlucose,
  exercise,
  calories,
  distance,
  nutrition,
  sleep,
  weight,
  bodyFat,
  bmr,
  height,
}

class HistoryRecord {
  const HistoryRecord({
    required this.start,
    required this.end,
    required this.displayValue,
    required this.detail,
    this.primaryValue,
    this.secondaryValue,
    this.sourceName,
  });

  final DateTime start;
  final DateTime end;
  final String displayValue;
  final String detail;
  final double? primaryValue;
  final double? secondaryValue;
  final String? sourceName;

  VitalSample toSample() {
    return VitalSample(
      timestamp: end,
      primaryValue: primaryValue,
      secondaryValue: secondaryValue,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'start': start.toIso8601String(),
      'end': end.toIso8601String(),
      'displayValue': displayValue,
      'detail': detail,
      'primaryValue': primaryValue,
      'secondaryValue': secondaryValue,
      'sourceName': sourceName,
    };
  }

  static HistoryRecord? fromJson(Map<String, dynamic> json) {
    final start = json['start'];
    final end = json['end'];
    final displayValue = json['displayValue'];
    final detail = json['detail'];

    if (start is! String ||
        end is! String ||
        displayValue is! String ||
        detail is! String) {
      return null;
    }

    return HistoryRecord(
      start: DateTime.tryParse(start) ?? DateTime.now(),
      end: DateTime.tryParse(end) ?? DateTime.now(),
      displayValue: displayValue,
      detail: detail,
      primaryValue: (json['primaryValue'] as num?)?.toDouble(),
      secondaryValue: (json['secondaryValue'] as num?)?.toDouble(),
      sourceName: json['sourceName'] as String?,
    );
  }
}

class HistoryMetricData {
  const HistoryMetricData({
    required this.key,
    required this.label,
    required this.tabLabel,
    required this.unit,
    required this.records,
    required this.chartSamples,
    required this.summaryValue,
    required this.summaryDetail,
    required this.emptyMessage,
    this.latestAt,
    this.usedCachedRecords = false,
  });

  final HistoryMetricKey key;
  final String label;
  final String tabLabel;
  final String unit;
  final List<HistoryRecord> records;
  final List<VitalSample> chartSamples;
  final String summaryValue;
  final String summaryDetail;
  final String emptyMessage;
  final DateTime? latestAt;
  final bool usedCachedRecords;

  bool get hasData => records.isNotEmpty;
}

class HistoryBundleData {
  const HistoryBundleData({
    required this.metrics,
    required this.fetchedAt,
    required this.lookbackDays,
    this.statusMessage,
    this.usedCachedMetrics = false,
  });

  final Map<HistoryMetricKey, HistoryMetricData> metrics;
  final DateTime fetchedAt;
  final int lookbackDays;
  final String? statusMessage;
  final bool usedCachedMetrics;
}
