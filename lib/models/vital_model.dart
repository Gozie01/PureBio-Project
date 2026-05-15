import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum VitalType {
  heartRate,
  bloodOxygen,
  bloodPressure,
  temperature,
}

enum VitalSeverity {
  normal,
  warning,
  critical,
  unavailable,
}

class VitalSample {
  const VitalSample({
    required this.timestamp,
    this.primaryValue,
    this.secondaryValue,
  });

  final DateTime timestamp;
  final double? primaryValue;
  final double? secondaryValue;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'timestamp': timestamp.toIso8601String(),
      'primaryValue': primaryValue,
      'secondaryValue': secondaryValue,
    };
  }

  static VitalSample? fromJson(Map<String, dynamic> json) {
    final timestampValue = json['timestamp'];
    if (timestampValue is! String) {
      return null;
    }

    return VitalSample(
      timestamp: DateTime.tryParse(timestampValue) ?? DateTime.now(),
      primaryValue: (json['primaryValue'] as num?)?.toDouble(),
      secondaryValue: (json['secondaryValue'] as num?)?.toDouble(),
    );
  }
}

class VitalReading {
  const VitalReading({
    required this.type,
    required this.label,
    required this.unit,
    required this.statusLabel,
    required this.severity,
    required this.history,
    this.primaryValue,
    this.secondaryValue,
    this.measuredAt,
    this.helperText,
  });

  final VitalType type;
  final String label;
  final String unit;
  final String statusLabel;
  final VitalSeverity severity;
  final List<VitalSample> history;
  final double? primaryValue;
  final double? secondaryValue;
  final DateTime? measuredAt;
  final String? helperText;

  bool get hasData => primaryValue != null;

  String get displayValue {
    if (!hasData) {
      return '--';
    }

    if (type == VitalType.bloodPressure && secondaryValue != null) {
      return '${primaryValue!.round()}/${secondaryValue!.round()}';
    }

    if (type == VitalType.temperature) {
      return primaryValue!.toStringAsFixed(1);
    }

    return primaryValue!.round().toString();
  }

  String get measuredLabel {
    if (measuredAt == null) {
      return helperText ?? 'No measurement synced yet.';
    }

    return 'Measured ${DateFormat('MMM d, h:mm a').format(measuredAt!)}';
  }

  Color get accentColor {
    switch (severity) {
      case VitalSeverity.normal:
        return const Color(0xFF167C5A);
      case VitalSeverity.warning:
        return const Color(0xFFB76A15);
      case VitalSeverity.critical:
        return const Color(0xFFB5392F);
      case VitalSeverity.unavailable:
        return const Color(0xFF6D7882);
    }
  }
}

class HealthDashboardData {
  const HealthDashboardData({
    required this.connectionStatus,
    required this.connectionStatusLabel,
    required this.healthConnectActionLabel,
    required this.lookbackDays,
    required this.fetchedAt,
    required this.vitals,
    this.errorMessage,
    this.emptyStateMessage,
  });

  final String connectionStatus;
  final String connectionStatusLabel;
  final String healthConnectActionLabel;
  final int lookbackDays;
  final DateTime fetchedAt;
  final List<VitalReading> vitals;
  final String? errorMessage;
  final String? emptyStateMessage;

  bool get hasError => errorMessage != null && errorMessage!.isNotEmpty;

  bool get hasAnyData => vitals.any((vital) => vital.hasData);

  bool get showEmptyState => !hasError && !hasAnyData;

  int get syncedCount => vitals.where((vital) => vital.hasData).length;

  int get unavailableCount => vitals.length - syncedCount;

  DateTime? get latestMeasurementAt {
    final datedVitals = vitals
        .where((vital) => vital.measuredAt != null)
        .map((vital) => vital.measuredAt!)
        .toList();

    if (datedVitals.isEmpty) {
      return null;
    }

    datedVitals.sort((left, right) => right.compareTo(left));
    return datedVitals.first;
  }
}
