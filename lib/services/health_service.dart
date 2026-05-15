import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:health/health.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/history_model.dart';
import '../models/vital_model.dart';

enum CaregiverShareRange {
  recent,
  daily,
  monthly,
}

class HealthService {
  HealthService();

  static const MethodChannel _platformChannel =
      MethodChannel('purebio/health_connect');
  static const int _defaultLookbackDays = 30;
  static const int _maxStoredSamples = 20;
  static const int _maxStoredHistoryRecords = 120;

  static const List<HealthDataType> _dashboardTypes = <HealthDataType>[
    HealthDataType.HEART_RATE,
    HealthDataType.BLOOD_OXYGEN,
    HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
    HealthDataType.BLOOD_PRESSURE_DIASTOLIC,
    HealthDataType.BODY_TEMPERATURE,
  ];

  static const List<HealthDataType> _historyTypes = <HealthDataType>[
    HealthDataType.HEART_RATE,
    HealthDataType.BLOOD_OXYGEN,
    HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
    HealthDataType.BLOOD_PRESSURE_DIASTOLIC,
    HealthDataType.BODY_TEMPERATURE,
    HealthDataType.BLOOD_GLUCOSE,
    HealthDataType.WORKOUT,
    HealthDataType.TOTAL_CALORIES_BURNED,
    HealthDataType.DISTANCE_DELTA,
    HealthDataType.NUTRITION,
    HealthDataType.SLEEP_SESSION,
    HealthDataType.WEIGHT,
    HealthDataType.BODY_FAT_PERCENTAGE,
    HealthDataType.BASAL_ENERGY_BURNED,
    HealthDataType.HEIGHT,
  ];

  final Health _health = Health();
  bool _isConfigured = false;

  Future<HealthDashboardData> fetchDashboardData({
    Duration lookbackWindow = const Duration(days: _defaultLookbackDays),
  }) async {
    await _configure();

    final status = await _getConnectionStatus();
    final lookbackDays = lookbackWindow.inDays;

    if (status != HealthConnectSdkStatus.sdkAvailable) {
      return HealthDashboardData(
        connectionStatus: status.name,
        connectionStatusLabel: _connectionStatusLabel(status),
        healthConnectActionLabel: _healthConnectActionLabel(status),
        lookbackDays: lookbackDays,
        fetchedAt: DateTime.now(),
        vitals: _emptyVitals(
          helperText: 'Health Connect data is not available on this phone yet.',
        ),
        errorMessage: _healthConnectUnavailableMessage(status),
      );
    }

    try {
      final authorized = await _ensurePermissions(_dashboardTypes);
      if (!authorized) {
        return HealthDashboardData(
          connectionStatus: status.name,
          connectionStatusLabel: _connectionStatusLabel(status),
          healthConnectActionLabel: _healthConnectActionLabel(status),
          lookbackDays: lookbackDays,
          fetchedAt: DateTime.now(),
          vitals: _emptyVitals(
            helperText: 'Grant Health Connect access to load your vitals.',
          ),
          errorMessage: 'Health Connect permission was not granted.',
        );
      }

      final now = DateTime.now();
      final start = now.subtract(lookbackWindow);
      final cachedHistory = await _loadCachedVitalHistory();
      final points = await _health.getHealthDataFromTypes(
        types: _dashboardTypes,
        startTime: start,
        endTime: now,
      );

      final deduped = _health.removeDuplicates(points)
        ..sort((left, right) => right.dateTo.compareTo(left.dateTo));

      final vitals = <VitalReading>[
        _buildSingleReading(
          type: VitalType.heartRate,
          label: 'Heart Rate',
          unit: 'bpm',
          points: deduped
              .where((point) => point.type == HealthDataType.HEART_RATE)
              .toList(),
          cachedHistory: cachedHistory[VitalType.heartRate] ?? const <VitalSample>[],
          lookbackDays: lookbackDays,
        ),
        _buildSingleReading(
          type: VitalType.bloodOxygen,
          label: 'SpO2',
          unit: '%',
          points: deduped
              .where((point) => point.type == HealthDataType.BLOOD_OXYGEN)
              .toList(),
          cachedHistory:
              cachedHistory[VitalType.bloodOxygen] ?? const <VitalSample>[],
          lookbackDays: lookbackDays,
        ),
        _buildBloodPressureReading(
          systolicPoints: deduped
              .where(
                (point) => point.type == HealthDataType.BLOOD_PRESSURE_SYSTOLIC,
              )
              .toList(),
          diastolicPoints: deduped
              .where(
                (point) => point.type == HealthDataType.BLOOD_PRESSURE_DIASTOLIC,
              )
              .toList(),
          cachedHistory:
              cachedHistory[VitalType.bloodPressure] ?? const <VitalSample>[],
          lookbackDays: lookbackDays,
        ),
        _buildSingleReading(
          type: VitalType.temperature,
          label: 'Temperature',
          unit: 'deg C',
          points: deduped
              .where((point) => point.type == HealthDataType.BODY_TEMPERATURE)
              .toList(),
          cachedHistory:
              cachedHistory[VitalType.temperature] ?? const <VitalSample>[],
          lookbackDays: lookbackDays,
        ),
      ];

      await _persistLatestSamples(vitals);

      return HealthDashboardData(
        connectionStatus: status.name,
        connectionStatusLabel: _connectionStatusLabel(status),
        healthConnectActionLabel: _healthConnectActionLabel(status),
        lookbackDays: lookbackDays,
        fetchedAt: now,
        vitals: vitals,
        emptyStateMessage: _emptyStateMessage(lookbackDays),
      );
    } catch (error) {
      return HealthDashboardData(
        connectionStatus: status.name,
        connectionStatusLabel: _connectionStatusLabel(status),
        healthConnectActionLabel: _healthConnectActionLabel(status),
        lookbackDays: lookbackDays,
        fetchedAt: DateTime.now(),
        vitals: _emptyVitals(
          helperText: 'No synced measurements were returned by Health Connect.',
        ),
        errorMessage: error.toString(),
      );
    }
  }

  Future<HistoryBundleData> fetchHistoryBundle({
    Duration lookbackWindow = const Duration(days: _defaultLookbackDays),
  }) async {
    await _configure();

    final now = DateTime.now();
    final lookbackDays = lookbackWindow.inDays;
    final cachedRecords = await _loadCachedMetricRecords();
    final status = await _getConnectionStatus();

    if (status != HealthConnectSdkStatus.sdkAvailable) {
      return HistoryBundleData(
        metrics: _buildHistoryMetrics(
          points: const <HealthDataPoint>[],
          cachedRecords: cachedRecords,
          lookbackDays: lookbackDays,
        ),
        fetchedAt: now,
        lookbackDays: lookbackDays,
        statusMessage: _healthConnectUnavailableMessage(status),
        usedCachedMetrics: cachedRecords.values.any((records) => records.isNotEmpty),
      );
    }

    final authorized = await _ensurePermissions(_historyTypes);
    if (!authorized) {
      return HistoryBundleData(
        metrics: _buildHistoryMetrics(
          points: const <HealthDataPoint>[],
          cachedRecords: cachedRecords,
          lookbackDays: lookbackDays,
        ),
        fetchedAt: now,
        lookbackDays: lookbackDays,
        statusMessage:
            'Health Connect permission was not granted for the full history view.',
        usedCachedMetrics: cachedRecords.values.any((records) => records.isNotEmpty),
      );
    }

    try {
      final start = now.subtract(lookbackWindow);
      final points = await _health.getHealthDataFromTypes(
        types: _historyTypes,
        startTime: start,
        endTime: now,
      );

      final deduped = _health.removeDuplicates(points)
        ..sort((left, right) => right.dateTo.compareTo(left.dateTo));

      final metrics = _buildHistoryMetrics(
        points: deduped,
        cachedRecords: cachedRecords,
        lookbackDays: lookbackDays,
      );

      await _persistHistoryRecords(metrics);

      return HistoryBundleData(
        metrics: metrics,
        fetchedAt: now,
        lookbackDays: lookbackDays,
        usedCachedMetrics: metrics.values.any((metric) => metric.usedCachedRecords),
      );
    } catch (error) {
      return HistoryBundleData(
        metrics: _buildHistoryMetrics(
          points: const <HealthDataPoint>[],
          cachedRecords: cachedRecords,
          lookbackDays: lookbackDays,
        ),
        fetchedAt: now,
        lookbackDays: lookbackDays,
        statusMessage: 'Health Connect refresh failed. Showing cached history if available.',
        usedCachedMetrics: true,
      );
    }
  }

  Future<void> openOrInstallHealthConnect() async {
    try {
      await _platformChannel.invokeMethod<void>('openOrInstallHealthConnect');
    } catch (_) {
      await _health.installHealthConnect();
    }
  }

  Future<void> shareCaregiverReport({
    CaregiverShareRange range = CaregiverShareRange.monthly,
  }) async {
    final fetchWindow = _bundleWindowForRange(range);
    final bundle = await fetchHistoryBundle(lookbackWindow: fetchWindow);
    final scopedBundle = _scopedBundleForRange(bundle, range);
    final now = DateTime.now();
    final exportDirectory = await getTemporaryDirectory();
    final timestamp = now.toIso8601String().replaceAll(':', '-');
    final filePrefix = _filePrefixForRange(range);
    final summaryFile = File(
      '${exportDirectory.path}${Platform.pathSeparator}${filePrefix}_summary_$timestamp.txt',
    );
    final csvFile = File(
      '${exportDirectory.path}${Platform.pathSeparator}${filePrefix}_records_$timestamp.csv',
    );

    await summaryFile.writeAsString(
      _buildCaregiverSummary(scopedBundle, now, range),
    );
    await csvFile.writeAsString(_buildCaregiverCsv(scopedBundle));

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[
          XFile(summaryFile.path, mimeType: 'text/plain'),
          XFile(csvFile.path, mimeType: 'text/csv'),
        ],
        subject: _shareSubjectForRange(range),
        text:
            '${_shareBodyForRange(range)} '
            'Shared by the owner from the PureBio app.',
        fileNameOverrides: <String>[
          '${filePrefix}_summary.txt',
          '${filePrefix}_records.csv',
        ],
      ),
    );
  }

  Future<void> _configure() async {
    if (_isConfigured) {
      return;
    }

    await _health.configure();
    _isConfigured = true;
  }

  Future<HealthConnectSdkStatus> _getConnectionStatus() async {
    try {
      final status = await _health.getHealthConnectSdkStatus();
      return status ?? HealthConnectSdkStatus.sdkUnavailable;
    } catch (_) {
      return HealthConnectSdkStatus.sdkUnavailable;
    }
  }

  Future<bool> _ensurePermissions(List<HealthDataType> types) async {
    final permissions = List<HealthDataAccess>.filled(
      types.length,
      HealthDataAccess.READ,
    );

    final hasPermissions =
        await _health.hasPermissions(types, permissions: permissions) ?? false;
    if (hasPermissions) {
      return true;
    }

    final authorized = await _health.requestAuthorization(
      types,
      permissions: permissions,
    );

    if (authorized) {
      try {
        await _health.requestHealthDataHistoryAuthorization();
      } catch (_) {
        // Access to older data is optional for this sample.
      }
    }

    return authorized;
  }

  List<VitalReading> _emptyVitals({required String helperText}) {
    return <VitalReading>[
      _unavailableReading(
        type: VitalType.heartRate,
        label: 'Heart Rate',
        unit: 'bpm',
        helperText: helperText,
      ),
      _unavailableReading(
        type: VitalType.bloodOxygen,
        label: 'SpO2',
        unit: '%',
        helperText: helperText,
      ),
      _unavailableReading(
        type: VitalType.bloodPressure,
        label: 'Blood Pressure',
        unit: 'mmHg',
        helperText: helperText,
      ),
      _unavailableReading(
        type: VitalType.temperature,
        label: 'Temperature',
        unit: 'deg C',
        helperText: helperText,
      ),
    ];
  }

  VitalReading _unavailableReading({
    required VitalType type,
    required String label,
    required String unit,
    required String helperText,
  }) {
    return VitalReading(
      type: type,
      label: label,
      unit: unit,
      statusLabel: _statusLabel(VitalSeverity.unavailable),
      severity: VitalSeverity.unavailable,
      history: const <VitalSample>[],
      helperText: helperText,
    );
  }

  VitalReading _buildSingleReading({
    required VitalType type,
    required String label,
    required String unit,
    required List<HealthDataPoint> points,
    required List<VitalSample> cachedHistory,
    required int lookbackDays,
  }) {
    final latest = points.isNotEmpty ? points.first : null;
    final latestValue = latest == null ? null : _numericFromPoint(latest);
    final liveHistory = points
        .take(7)
        .map(
          (point) => VitalSample(
            timestamp: point.dateTo,
            primaryValue: _numericFromPoint(point),
          ),
        )
        .where((sample) => sample.primaryValue != null)
        .toList();
    final history = _mergeHistory(liveHistory, cachedHistory);

    final severity = _severityForSingle(type, latestValue);
    return VitalReading(
      type: type,
      label: label,
      unit: unit,
      primaryValue: latestValue,
      measuredAt: latest?.dateTo,
      history: history,
      severity: severity,
      statusLabel: _statusLabel(severity),
      helperText: points.isEmpty
          ? 'No synced measurement found in the last $lookbackDays days.'
          : null,
    );
  }

  VitalReading _buildBloodPressureReading({
    required List<HealthDataPoint> systolicPoints,
    required List<HealthDataPoint> diastolicPoints,
    required List<VitalSample> cachedHistory,
    required int lookbackDays,
  }) {
    final systolic = systolicPoints.isNotEmpty ? systolicPoints.first : null;
    final diastolic = diastolicPoints.isNotEmpty ? diastolicPoints.first : null;

    final systolicValue = systolic == null ? null : _numericFromPoint(systolic);
    final diastolicValue = diastolic == null ? null : _numericFromPoint(diastolic);

    final historyLength = systolicPoints.length < diastolicPoints.length
        ? systolicPoints.length
        : diastolicPoints.length;

    final liveHistory = <VitalSample>[];
    for (var index = 0; index < historyLength && index < 7; index++) {
      liveHistory.add(
        VitalSample(
          timestamp: systolicPoints[index].dateTo,
          primaryValue: _numericFromPoint(systolicPoints[index]),
          secondaryValue: _numericFromPoint(diastolicPoints[index]),
        ),
      );
    }
    final history = _mergeHistory(liveHistory, cachedHistory);

    final severity = _severityForBloodPressure(systolicValue, diastolicValue);
    final measuredAt = systolic?.dateTo ?? diastolic?.dateTo;

    return VitalReading(
      type: VitalType.bloodPressure,
      label: 'Blood Pressure',
      unit: 'mmHg',
      primaryValue: systolicValue,
      secondaryValue: diastolicValue,
      measuredAt: measuredAt,
      history: history,
      severity: severity,
      statusLabel: _statusLabel(severity),
      helperText: measuredAt == null
          ? 'No synced measurement found in the last $lookbackDays days.'
          : null,
    );
  }

  Map<HistoryMetricKey, HistoryMetricData> _buildHistoryMetrics({
    required List<HealthDataPoint> points,
    required Map<HistoryMetricKey, List<HistoryRecord>> cachedRecords,
    required int lookbackDays,
  }) {
    final heartRatePoints =
        points.where((point) => point.type == HealthDataType.HEART_RATE).toList();
    final bloodOxygenPoints = points
        .where((point) => point.type == HealthDataType.BLOOD_OXYGEN)
        .toList();
    final systolicPoints = points
        .where((point) => point.type == HealthDataType.BLOOD_PRESSURE_SYSTOLIC)
        .toList();
    final diastolicPoints = points
        .where((point) => point.type == HealthDataType.BLOOD_PRESSURE_DIASTOLIC)
        .toList();
    final temperaturePoints = points
        .where((point) => point.type == HealthDataType.BODY_TEMPERATURE)
        .toList();
    final bloodGlucosePoints = points
        .where((point) => point.type == HealthDataType.BLOOD_GLUCOSE)
        .toList();
    final workoutPoints =
        points.where((point) => point.type == HealthDataType.WORKOUT).toList();
    final caloriePoints = points
        .where((point) => point.type == HealthDataType.TOTAL_CALORIES_BURNED)
        .toList();
    final distancePoints = points
        .where((point) => point.type == HealthDataType.DISTANCE_DELTA)
        .toList();
    final nutritionPoints =
        points.where((point) => point.type == HealthDataType.NUTRITION).toList();
    final sleepPoints = points
        .where((point) => point.type == HealthDataType.SLEEP_SESSION)
        .toList();
    final weightPoints =
        points.where((point) => point.type == HealthDataType.WEIGHT).toList();
    final bodyFatPoints = points
        .where((point) => point.type == HealthDataType.BODY_FAT_PERCENTAGE)
        .toList();
    final bmrPoints = points
        .where((point) => point.type == HealthDataType.BASAL_ENERGY_BURNED)
        .toList();
    final heightPoints =
        points.where((point) => point.type == HealthDataType.HEIGHT).toList();

    return <HistoryMetricKey, HistoryMetricData>{
      HistoryMetricKey.heartRate: _finalizeMetricData(
        key: HistoryMetricKey.heartRate,
        label: 'Heart Rate',
        tabLabel: 'Heart',
        unit: 'bpm',
        liveRecords: _numericRecords(
          points: heartRatePoints,
          formatter: (value) => '${value.round()} bpm',
          detailBuilder: (point, value) => _syncedDetail(point.sourceName),
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.heartRate] ?? const <HistoryRecord>[],
        emptyMessage: 'No heart rate records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.bloodOxygen: _finalizeMetricData(
        key: HistoryMetricKey.bloodOxygen,
        label: 'Blood Oxygen',
        tabLabel: 'SpO2',
        unit: '%',
        liveRecords: _numericRecords(
          points: bloodOxygenPoints,
          formatter: (value) => '${value.round()} %',
          detailBuilder: (point, value) => _syncedDetail(point.sourceName),
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.bloodOxygen] ?? const <HistoryRecord>[],
        emptyMessage: 'No blood oxygen records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.bloodPressure: _finalizeMetricData(
        key: HistoryMetricKey.bloodPressure,
        label: 'Blood Pressure',
        tabLabel: 'BP',
        unit: 'mmHg',
        liveRecords: _bloodPressureRecords(
          systolicPoints: systolicPoints,
          diastolicPoints: diastolicPoints,
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.bloodPressure] ?? const <HistoryRecord>[],
        emptyMessage: 'No blood pressure records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.temperature: _finalizeMetricData(
        key: HistoryMetricKey.temperature,
        label: 'Temperature',
        tabLabel: 'Temp',
        unit: 'deg C',
        liveRecords: _numericRecords(
          points: temperaturePoints,
          formatter: (value) => '${value.toStringAsFixed(1)} deg C',
          detailBuilder: (point, value) => _syncedDetail(point.sourceName),
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.temperature] ?? const <HistoryRecord>[],
        emptyMessage: 'No temperature records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.bloodGlucose: _finalizeMetricData(
        key: HistoryMetricKey.bloodGlucose,
        label: 'Blood Glucose',
        tabLabel: 'Glucose',
        unit: 'mg/dL',
        liveRecords: _numericRecords(
          points: bloodGlucosePoints,
          formatter: (value) => '${value.round()} mg/dL',
          detailBuilder: (point, value) => _syncedDetail(point.sourceName),
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.bloodGlucose] ?? const <HistoryRecord>[],
        emptyMessage: 'No blood glucose records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.exercise: _finalizeMetricData(
        key: HistoryMetricKey.exercise,
        label: 'Exercise Sessions',
        tabLabel: 'Exercise',
        unit: 'min',
        liveRecords: _exerciseRecords(workoutPoints),
        cachedRecords: cachedRecords[HistoryMetricKey.exercise] ?? const <HistoryRecord>[],
        emptyMessage: 'No exercise sessions were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.calories: _finalizeMetricData(
        key: HistoryMetricKey.calories,
        label: 'Calories Burned',
        tabLabel: 'Calories',
        unit: 'kcal',
        liveRecords: _numericRecords(
          points: caloriePoints,
          formatter: (value) => '${value.round()} kcal',
          detailBuilder: (point, value) => _syncedDetail(point.sourceName),
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.calories] ?? const <HistoryRecord>[],
        emptyMessage: 'No calorie burn records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.distance: _finalizeMetricData(
        key: HistoryMetricKey.distance,
        label: 'Distance',
        tabLabel: 'Distance',
        unit: 'km',
        liveRecords: _numericRecords(
          points: distancePoints,
          formatter: (value) => _formatDistanceMeters(value),
          detailBuilder: (point, value) => _syncedDetail(point.sourceName),
          primaryTransform: (value) => value / 1000,
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.distance] ?? const <HistoryRecord>[],
        emptyMessage: 'No distance records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.nutrition: _finalizeMetricData(
        key: HistoryMetricKey.nutrition,
        label: 'Nutrition',
        tabLabel: 'Nutrition',
        unit: 'kcal',
        liveRecords: _nutritionRecords(nutritionPoints),
        cachedRecords: cachedRecords[HistoryMetricKey.nutrition] ?? const <HistoryRecord>[],
        emptyMessage: 'No nutrition records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.sleep: _finalizeMetricData(
        key: HistoryMetricKey.sleep,
        label: 'Sleep',
        tabLabel: 'Sleep',
        unit: 'hr',
        liveRecords: _sleepRecords(sleepPoints),
        cachedRecords: cachedRecords[HistoryMetricKey.sleep] ?? const <HistoryRecord>[],
        emptyMessage: 'No sleep records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.weight: _finalizeMetricData(
        key: HistoryMetricKey.weight,
        label: 'Weight',
        tabLabel: 'Weight',
        unit: 'kg',
        liveRecords: _numericRecords(
          points: weightPoints,
          formatter: (value) => '${value.toStringAsFixed(1)} kg',
          detailBuilder: (point, value) => _syncedDetail(point.sourceName),
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.weight] ?? const <HistoryRecord>[],
        emptyMessage: 'No weight records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.bodyFat: _finalizeMetricData(
        key: HistoryMetricKey.bodyFat,
        label: 'Body Fat',
        tabLabel: 'Body Fat',
        unit: '%',
        liveRecords: _numericRecords(
          points: bodyFatPoints,
          formatter: (value) => '${value.toStringAsFixed(1)} %',
          detailBuilder: (point, value) => _syncedDetail(point.sourceName),
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.bodyFat] ?? const <HistoryRecord>[],
        emptyMessage: 'No body fat records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.bmr: _finalizeMetricData(
        key: HistoryMetricKey.bmr,
        label: 'BMR',
        tabLabel: 'BMR',
        unit: 'kcal',
        liveRecords: _numericRecords(
          points: bmrPoints,
          formatter: (value) => '${value.round()} kcal',
          detailBuilder: (point, value) => _syncedDetail(point.sourceName),
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.bmr] ?? const <HistoryRecord>[],
        emptyMessage: 'No BMR records were found in the last $lookbackDays days.',
      ),
      HistoryMetricKey.height: _finalizeMetricData(
        key: HistoryMetricKey.height,
        label: 'Height',
        tabLabel: 'Height',
        unit: 'cm',
        liveRecords: _numericRecords(
          points: heightPoints,
          formatter: (value) => '${(value * 100).toStringAsFixed(1)} cm',
          detailBuilder: (point, value) => _syncedDetail(point.sourceName),
          primaryTransform: (value) => value * 100,
        ),
        cachedRecords: cachedRecords[HistoryMetricKey.height] ?? const <HistoryRecord>[],
        emptyMessage: 'No height records were found in the last $lookbackDays days.',
      ),
    };
  }

  HistoryMetricData _finalizeMetricData({
    required HistoryMetricKey key,
    required String label,
    required String tabLabel,
    required String unit,
    required List<HistoryRecord> liveRecords,
    required List<HistoryRecord> cachedRecords,
    required String emptyMessage,
  }) {
    final sortedLiveRecords = List<HistoryRecord>.from(liveRecords)
      ..sort((left, right) => right.end.compareTo(left.end));
    final sortedCachedRecords = List<HistoryRecord>.from(cachedRecords)
      ..sort((left, right) => right.end.compareTo(left.end));

    final usingCache = sortedLiveRecords.isEmpty && sortedCachedRecords.isNotEmpty;
    final records = usingCache ? sortedCachedRecords : sortedLiveRecords;
    final latest = records.isNotEmpty ? records.first : null;

    return HistoryMetricData(
      key: key,
      label: label,
      tabLabel: tabLabel,
      unit: unit,
      records: records,
      chartSamples: records
          .map((record) => record.toSample())
          .where(
            (sample) =>
                sample.primaryValue != null || sample.secondaryValue != null,
          )
          .toList(),
      summaryValue: latest?.displayValue ?? '--',
      summaryDetail: latest?.detail ?? emptyMessage,
      emptyMessage: emptyMessage,
      latestAt: latest?.end,
      usedCachedRecords: usingCache,
    );
  }

  List<HistoryRecord> _numericRecords({
    required List<HealthDataPoint> points,
    required String Function(double value) formatter,
    required String Function(HealthDataPoint point, double value) detailBuilder,
    double Function(double value)? primaryTransform,
  }) {
    final records = <HistoryRecord>[];

    for (final point in points) {
      final value = _numericFromPoint(point);
      if (value == null) {
        continue;
      }

      records.add(
        HistoryRecord(
          start: point.dateFrom,
          end: point.dateTo,
          displayValue: formatter(value),
          detail: detailBuilder(point, value),
          primaryValue: primaryTransform == null ? value : primaryTransform(value),
          sourceName: point.sourceName,
        ),
      );
    }

    return records;
  }

  List<HistoryRecord> _bloodPressureRecords({
    required List<HealthDataPoint> systolicPoints,
    required List<HealthDataPoint> diastolicPoints,
  }) {
    final records = <HistoryRecord>[];
    final pairCount = systolicPoints.length < diastolicPoints.length
        ? systolicPoints.length
        : diastolicPoints.length;

    for (var index = 0; index < pairCount; index++) {
      final systolic = _numericFromPoint(systolicPoints[index]);
      final diastolic = _numericFromPoint(diastolicPoints[index]);
      if (systolic == null || diastolic == null) {
        continue;
      }

      records.add(
        HistoryRecord(
          start: systolicPoints[index].dateFrom,
          end: systolicPoints[index].dateTo,
          displayValue: '${systolic.round()}/${diastolic.round()} mmHg',
          detail: _syncedDetail(systolicPoints[index].sourceName),
          primaryValue: systolic,
          secondaryValue: diastolic,
          sourceName: systolicPoints[index].sourceName,
        ),
      );
    }

    return records;
  }

  List<HistoryRecord> _exerciseRecords(List<HealthDataPoint> workoutPoints) {
    final records = <HistoryRecord>[];

    for (final point in workoutPoints) {
      final durationMinutes = point.dateTo
          .difference(point.dateFrom)
          .inMinutes
          .toDouble();
      final workoutValue =
          point.value is WorkoutHealthValue ? point.value as WorkoutHealthValue : null;
      final activity = workoutValue == null
          ? 'Workout'
          : _titleize(workoutValue.workoutActivityType.name);
      final calories = workoutValue?.totalEnergyBurned ?? point.workoutSummary?.totalEnergyBurned;
      final distance = workoutValue?.totalDistance ?? point.workoutSummary?.totalDistance;

      final detailParts = <String>[activity];
      if (distance != null && distance > 0) {
        detailParts.add(_formatDistanceMeters(distance.toDouble()));
      }
      if (calories != null && calories > 0) {
        detailParts.add('${calories.round()} kcal');
      }

      records.add(
        HistoryRecord(
          start: point.dateFrom,
          end: point.dateTo,
          displayValue: '${durationMinutes.round()} min',
          detail: detailParts.join(' · '),
          primaryValue: durationMinutes,
          sourceName: point.sourceName,
        ),
      );
    }

    return records;
  }

  List<HistoryRecord> _nutritionRecords(List<HealthDataPoint> points) {
    final records = <HistoryRecord>[];

    for (final point in points) {
      final value =
          point.value is NutritionHealthValue ? point.value as NutritionHealthValue : null;
      if (value == null) {
        continue;
      }

      final detailParts = <String>[];
      if (value.mealType != null && value.mealType!.isNotEmpty) {
        detailParts.add(_titleize(value.mealType!));
      }
      if (value.protein != null) {
        detailParts.add('${value.protein!.toStringAsFixed(0)}g protein');
      }
      if (value.carbs != null) {
        detailParts.add('${value.carbs!.toStringAsFixed(0)}g carbs');
      }
      if (value.fat != null) {
        detailParts.add('${value.fat!.toStringAsFixed(0)}g fat');
      }

      final displayValue = value.calories == null
          ? (value.name?.isNotEmpty ?? false ? value.name! : 'Meal logged')
          : '${value.calories!.round()} kcal';

      final detail = detailParts.isEmpty
          ? (value.name?.isNotEmpty ?? false
              ? value.name!
              : _syncedDetail(point.sourceName))
          : detailParts.join(' · ');

      records.add(
        HistoryRecord(
          start: point.dateFrom,
          end: point.dateTo,
          displayValue: displayValue,
          detail: detail,
          primaryValue: value.calories,
          sourceName: point.sourceName,
        ),
      );
    }

    return records;
  }

  List<HistoryRecord> _sleepRecords(List<HealthDataPoint> points) {
    final records = <HistoryRecord>[];

    for (final point in points) {
      final numericValue = _numericFromPoint(point);
      final minutes = numericValue ??
          point.dateTo.difference(point.dateFrom).inMinutes.toDouble();

      records.add(
        HistoryRecord(
          start: point.dateFrom,
          end: point.dateTo,
          displayValue: _formatDurationMinutes(minutes),
          detail: 'Sleep session · ${_syncedDetail(point.sourceName)}',
          primaryValue: minutes / 60,
          sourceName: point.sourceName,
        ),
      );
    }

    return records;
  }

  double? _numericFromPoint(HealthDataPoint point) {
    final value = point.value;

    if (value is NumericHealthValue) {
      return value.numericValue.toDouble();
    }

    final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(value.toString());
    if (match == null) {
      return null;
    }

    return double.tryParse(match.group(0)!);
  }

  VitalSeverity _severityForSingle(VitalType type, double? value) {
    if (value == null) {
      return VitalSeverity.unavailable;
    }

    switch (type) {
      case VitalType.heartRate:
        if (value >= 60 && value <= 100) {
          return VitalSeverity.normal;
        }
        if ((value >= 50 && value < 60) || (value > 100 && value <= 110)) {
          return VitalSeverity.warning;
        }
        return VitalSeverity.critical;
      case VitalType.bloodOxygen:
        if (value >= 95) {
          return VitalSeverity.normal;
        }
        if (value >= 90) {
          return VitalSeverity.warning;
        }
        return VitalSeverity.critical;
      case VitalType.temperature:
        if (value >= 36.1 && value <= 37.5) {
          return VitalSeverity.normal;
        }
        if ((value >= 35.5 && value < 36.1) ||
            (value > 37.5 && value <= 38.3)) {
          return VitalSeverity.warning;
        }
        return VitalSeverity.critical;
      case VitalType.bloodPressure:
        return VitalSeverity.unavailable;
    }
  }

  VitalSeverity _severityForBloodPressure(
    double? systolic,
    double? diastolic,
  ) {
    if (systolic == null || diastolic == null) {
      return VitalSeverity.unavailable;
    }

    if (systolic < 120 && diastolic < 80) {
      return VitalSeverity.normal;
    }
    if (systolic < 140 && diastolic < 90) {
      return VitalSeverity.warning;
    }
    return VitalSeverity.critical;
  }

  String _statusLabel(VitalSeverity severity) {
    switch (severity) {
      case VitalSeverity.normal:
        return 'Normal';
      case VitalSeverity.warning:
        return 'Warning';
      case VitalSeverity.critical:
        return 'Critical';
      case VitalSeverity.unavailable:
        return 'Unavailable';
    }
  }

  String _connectionStatusLabel(HealthConnectSdkStatus status) {
    switch (status) {
      case HealthConnectSdkStatus.sdkAvailable:
        return 'Available';
      case HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired:
        return 'Update required';
      case HealthConnectSdkStatus.sdkUnavailable:
        return 'Not installed';
    }
  }

  String _healthConnectActionLabel(HealthConnectSdkStatus status) {
    switch (status) {
      case HealthConnectSdkStatus.sdkAvailable:
        return 'Open Health Connect';
      case HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired:
        return 'Update Health Connect';
      case HealthConnectSdkStatus.sdkUnavailable:
        return 'Install Health Connect';
    }
  }

  String _emptyStateMessage(int lookbackDays) {
    return 'No Health Connect records were found in the last $lookbackDays days. '
        'Check that Samsung Health is allowed to share data with Health Connect, '
        'sync your watch, then refresh.';
  }

  String _healthConnectUnavailableMessage(HealthConnectSdkStatus status) {
    switch (status) {
      case HealthConnectSdkStatus.sdkAvailable:
        return 'Health Connect is available.';
      case HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired:
        return 'Health Connect needs to be installed or updated on this phone before the app can read watch data.';
      case HealthConnectSdkStatus.sdkUnavailable:
        return 'Health Connect is not installed on this phone yet. Use the button below to open or install it.';
    }
  }

  String _syncedDetail(String sourceName) {
    return sourceName.isEmpty ? 'Synced from Health Connect' : 'Synced from $sourceName';
  }

  String _formatDistanceMeters(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }

    return '${meters.round()} m';
  }

  String _formatDurationMinutes(double minutes) {
    final totalMinutes = minutes.round();
    final hours = totalMinutes ~/ 60;
    final remainder = totalMinutes % 60;

    if (hours == 0) {
      return '$remainder min';
    }

    return '$hours h ${remainder.toString().padLeft(2, '0')}m';
  }

  String _titleize(String value) {
    return value
        .split('_')
        .where((part) => part.isNotEmpty)
        .map(
          (part) => '${part.substring(0, 1).toUpperCase()}${part.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  String _buildCaregiverSummary(
    HistoryBundleData bundle,
    DateTime generatedAt,
    CaregiverShareRange range,
  ) {
    final lines = <String>[
      _shareSubjectForRange(range),
      'Generated: ${generatedAt.toLocal()}',
      'Range: ${_shareBodyForRange(range)}',
      '',
      'This export was intentionally shared by the PureBio app owner.',
      'It contains Health Connect records that were available on the phone at export time.',
      '',
      'Metric summary:',
    ];

    for (final key in HistoryMetricKey.values) {
      final metric = bundle.metrics[key];
      if (metric == null) {
        continue;
      }

      final latestAt = metric.latestAt == null
          ? 'No recent record'
          : metric.latestAt!.toLocal().toString();
      lines.add(
        '- ${metric.label}: ${metric.summaryValue} | ${metric.records.length} records | latest: $latestAt',
      );
    }

    if (bundle.statusMessage != null && bundle.statusMessage!.isNotEmpty) {
      lines.add('');
      lines.add('Status note: ${bundle.statusMessage!}');
    }

    return lines.join('\n');
  }

  String _buildCaregiverCsv(HistoryBundleData bundle) {
    final rows = <String>[
      'metric,start,end,display_value,detail,primary_value,secondary_value,source_name,used_cached_records',
    ];

    for (final key in HistoryMetricKey.values) {
      final metric = bundle.metrics[key];
      if (metric == null) {
        continue;
      }

      if (metric.records.isEmpty) {
        rows.add(
          <String>[
            metric.label,
            '',
            '',
            '',
            metric.emptyMessage,
            '',
            '',
            '',
            '${metric.usedCachedRecords}',
          ].map(_csvEscape).join(','),
        );
        continue;
      }

      for (final record in metric.records) {
        rows.add(
          <String>[
            metric.label,
            record.start.toIso8601String(),
            record.end.toIso8601String(),
            record.displayValue,
            record.detail,
            record.primaryValue?.toString() ?? '',
            record.secondaryValue?.toString() ?? '',
            record.sourceName ?? '',
            '${metric.usedCachedRecords}',
          ].map(_csvEscape).join(','),
        );
      }
    }

    return rows.join('\n');
  }

  String _csvEscape(String value) {
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }

  Duration _bundleWindowForRange(CaregiverShareRange range) {
    switch (range) {
      case CaregiverShareRange.recent:
        return const Duration(days: 1);
      case CaregiverShareRange.daily:
        return const Duration(days: 1);
      case CaregiverShareRange.monthly:
        return const Duration(days: _defaultLookbackDays);
    }
  }

  HistoryBundleData _scopedBundleForRange(
    HistoryBundleData bundle,
    CaregiverShareRange range,
  ) {
    if (range == CaregiverShareRange.monthly) {
      return bundle;
    }

    final cutoff = DateTime.now().subtract(
      range == CaregiverShareRange.recent
          ? const Duration(hours: 6)
          : const Duration(days: 1),
    );

    final metrics = <HistoryMetricKey, HistoryMetricData>{};
    for (final entry in bundle.metrics.entries) {
      final filteredRecords = entry.value.records
          .where((record) => record.end.isAfter(cutoff))
          .toList()
        ..sort((left, right) => right.end.compareTo(left.end));
      final latest = filteredRecords.isNotEmpty ? filteredRecords.first : null;

      metrics[entry.key] = HistoryMetricData(
        key: entry.value.key,
        label: entry.value.label,
        tabLabel: entry.value.tabLabel,
        unit: entry.value.unit,
        records: filteredRecords,
        chartSamples: filteredRecords
            .map((record) => record.toSample())
            .where(
              (sample) =>
                  sample.primaryValue != null || sample.secondaryValue != null,
            )
            .toList(),
        summaryValue: latest?.displayValue ?? '--',
        summaryDetail: latest?.detail ??
            (range == CaregiverShareRange.recent
                ? 'No records were found in the last 6 hours.'
                : 'No records were found in the last 24 hours.'),
        emptyMessage: latest == null
            ? (range == CaregiverShareRange.recent
                ? 'No records were found in the last 6 hours.'
                : 'No records were found in the last 24 hours.')
            : entry.value.emptyMessage,
        latestAt: latest?.end,
        usedCachedRecords: entry.value.usedCachedRecords,
      );
    }

    return HistoryBundleData(
      metrics: metrics,
      fetchedAt: bundle.fetchedAt,
      lookbackDays: range == CaregiverShareRange.recent ? 1 : 1,
      statusMessage: bundle.statusMessage,
      usedCachedMetrics: bundle.usedCachedMetrics,
    );
  }

  String _shareSubjectForRange(CaregiverShareRange range) {
    switch (range) {
      case CaregiverShareRange.recent:
        return 'PureBio caregiver recent snapshot';
      case CaregiverShareRange.daily:
        return 'PureBio caregiver daily summary';
      case CaregiverShareRange.monthly:
        return 'PureBio caregiver 30-day export';
    }
  }

  String _shareBodyForRange(CaregiverShareRange range) {
    switch (range) {
      case CaregiverShareRange.recent:
        return 'PureBio recent snapshot from the last 6 hours.';
      case CaregiverShareRange.daily:
        return 'PureBio daily summary from the last 24 hours.';
      case CaregiverShareRange.monthly:
        return 'PureBio caregiver export for the last 30 days.';
    }
  }

  String _filePrefixForRange(CaregiverShareRange range) {
    switch (range) {
      case CaregiverShareRange.recent:
        return 'purebio_recent';
      case CaregiverShareRange.daily:
        return 'purebio_daily';
      case CaregiverShareRange.monthly:
        return 'purebio_30_day';
    }
  }

  Future<Map<VitalType, List<VitalSample>>> _loadCachedVitalHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final result = <VitalType, List<VitalSample>>{};

    for (final type in VitalType.values) {
      final raw = prefs.getString(_vitalHistoryKey(type));
      if (raw == null || raw.isEmpty) {
        result[type] = const <VitalSample>[];
        continue;
      }

      try {
        final decoded = jsonDecode(raw);
        if (decoded is! List) {
          result[type] = const <VitalSample>[];
          continue;
        }

        result[type] = decoded
            .whereType<Map>()
            .map(
              (item) => VitalSample.fromJson(
                item.map(
                  (key, value) => MapEntry(key.toString(), value),
                ),
              ),
            )
            .whereType<VitalSample>()
            .toList()
          ..sort((left, right) => right.timestamp.compareTo(left.timestamp));
      } catch (_) {
        result[type] = const <VitalSample>[];
      }
    }

    return result;
  }

  Future<void> _persistLatestSamples(List<VitalReading> vitals) async {
    final prefs = await SharedPreferences.getInstance();
    final cached = await _loadCachedVitalHistory();

    for (final vital in vitals) {
      final existing = cached[vital.type] ?? const <VitalSample>[];
      final latestSample = vital.measuredAt == null || !vital.hasData
          ? null
          : VitalSample(
              timestamp: vital.measuredAt!,
              primaryValue: vital.primaryValue,
              secondaryValue: vital.secondaryValue,
            );

      final merged = _mergeHistory(
        latestSample == null ? const <VitalSample>[] : <VitalSample>[latestSample],
        existing,
        maxItems: _maxStoredSamples,
      );

      await prefs.setString(
        _vitalHistoryKey(vital.type),
        jsonEncode(merged.map((sample) => sample.toJson()).toList()),
      );
    }
  }

  Future<Map<HistoryMetricKey, List<HistoryRecord>>> _loadCachedMetricRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final result = <HistoryMetricKey, List<HistoryRecord>>{};

    for (final key in HistoryMetricKey.values) {
      final raw = prefs.getString(_metricHistoryKey(key));
      if (raw == null || raw.isEmpty) {
        result[key] = const <HistoryRecord>[];
        continue;
      }

      try {
        final decoded = jsonDecode(raw);
        if (decoded is! List) {
          result[key] = const <HistoryRecord>[];
          continue;
        }

        result[key] = decoded
            .whereType<Map>()
            .map(
              (item) => HistoryRecord.fromJson(
                item.map(
                  (key, value) => MapEntry(key.toString(), value),
                ),
              ),
            )
            .whereType<HistoryRecord>()
            .toList()
          ..sort((left, right) => right.end.compareTo(left.end));
      } catch (_) {
        result[key] = const <HistoryRecord>[];
      }
    }

    return result;
  }

  Future<void> _persistHistoryRecords(
    Map<HistoryMetricKey, HistoryMetricData> metrics,
  ) async {
    final prefs = await SharedPreferences.getInstance();

    for (final entry in metrics.entries) {
      final trimmed = entry.value.records.take(_maxStoredHistoryRecords).toList();
      await prefs.setString(
        _metricHistoryKey(entry.key),
        jsonEncode(trimmed.map((record) => record.toJson()).toList()),
      );
    }
  }

  List<VitalSample> _mergeHistory(
    List<VitalSample> liveHistory,
    List<VitalSample> cachedHistory, {
    int maxItems = 7,
  }) {
    final merged = <String, VitalSample>{};

    for (final sample in <VitalSample>[...liveHistory, ...cachedHistory]) {
      final primary = sample.primaryValue?.toStringAsFixed(3) ?? 'null';
      final secondary = sample.secondaryValue?.toStringAsFixed(3) ?? 'null';
      final key = '${sample.timestamp.toIso8601String()}|$primary|$secondary';
      merged[key] = sample;
    }

    final values = merged.values.toList()
      ..sort((left, right) => right.timestamp.compareTo(left.timestamp));

    return values.take(maxItems).toList();
  }

  String _vitalHistoryKey(VitalType type) {
    switch (type) {
      case VitalType.heartRate:
        return 'history_heart_rate';
      case VitalType.bloodOxygen:
        return 'history_blood_oxygen';
      case VitalType.bloodPressure:
        return 'history_blood_pressure';
      case VitalType.temperature:
        return 'history_temperature';
    }
  }

  String _metricHistoryKey(HistoryMetricKey key) {
    switch (key) {
      case HistoryMetricKey.heartRate:
        return 'metric_history_heart_rate';
      case HistoryMetricKey.bloodOxygen:
        return 'metric_history_blood_oxygen';
      case HistoryMetricKey.bloodPressure:
        return 'metric_history_blood_pressure';
      case HistoryMetricKey.temperature:
        return 'metric_history_temperature';
      case HistoryMetricKey.bloodGlucose:
        return 'metric_history_blood_glucose';
      case HistoryMetricKey.exercise:
        return 'metric_history_exercise';
      case HistoryMetricKey.calories:
        return 'metric_history_calories';
      case HistoryMetricKey.distance:
        return 'metric_history_distance';
      case HistoryMetricKey.nutrition:
        return 'metric_history_nutrition';
      case HistoryMetricKey.sleep:
        return 'metric_history_sleep';
      case HistoryMetricKey.weight:
        return 'metric_history_weight';
      case HistoryMetricKey.bodyFat:
        return 'metric_history_body_fat';
      case HistoryMetricKey.bmr:
        return 'metric_history_bmr';
      case HistoryMetricKey.height:
        return 'metric_history_height';
    }
  }
}
