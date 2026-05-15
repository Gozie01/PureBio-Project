import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/history_model.dart';
import '../models/vital_model.dart';
import '../services/health_service.dart';
import '../widgets/trend_chart.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    required this.healthService,
    this.initialMetric = HistoryMetricKey.heartRate,
    super.key,
  });

  final HealthService healthService;
  final HistoryMetricKey initialMetric;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  HistoryBundleData? _bundle;
  bool _isLoading = true;
  bool _isSharing = false;
  int _selectedWindowDays = 30;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: HistoryMetricKey.values.length,
      vsync: this,
      initialIndex: HistoryMetricKey.values.indexOf(widget.initialMetric),
    );
    _loadHistory();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
    });

    final bundle = await widget.healthService.fetchHistoryBundle();

    if (!mounted) {
      return;
    }

    setState(() {
      _bundle = bundle;
      _isLoading = false;
    });
  }

  Future<void> _shareCaregiverReport(CaregiverShareRange range) async {
    if (_isSharing) {
      return;
    }

    setState(() {
      _isSharing = true;
    });

    try {
      await widget.healthService.shareCaregiverReport(range: range);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_shareLabel(range)} is ready to share from your phone.'),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not prepare the caregiver export: $error'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSharing = false;
        });
      }
    }
  }

  String _shareLabel(CaregiverShareRange range) {
    switch (range) {
      case CaregiverShareRange.recent:
        return 'Recent snapshot';
      case CaregiverShareRange.daily:
        return 'Daily summary';
      case CaregiverShareRange.monthly:
        return '30-day caregiver export';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('30-Day Health History'),
        actions: <Widget>[
          PopupMenuButton<CaregiverShareRange>(
            enabled: !_isSharing,
            tooltip: 'Share caregiver report',
            onSelected: _shareCaregiverReport,
            itemBuilder: (context) => const <PopupMenuEntry<CaregiverShareRange>>[
              PopupMenuItem<CaregiverShareRange>(
                value: CaregiverShareRange.recent,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.bolt_rounded),
                  title: Text('Share Recent Snapshot'),
                  subtitle: Text('Last 6 hours'),
                ),
              ),
              PopupMenuItem<CaregiverShareRange>(
                value: CaregiverShareRange.daily,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.today_rounded),
                  title: Text('Share Daily Summary'),
                  subtitle: Text('Last 24 hours'),
                ),
              ),
              PopupMenuItem<CaregiverShareRange>(
                value: CaregiverShareRange.monthly,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.calendar_month_rounded),
                  title: Text('Share 30-Day Export'),
                  subtitle: Text('Last 30 days'),
                ),
              ),
            ],
            icon: _isSharing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.share_rounded),
          ),
          IconButton(
            onPressed: _loadHistory,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh history',
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: <Color>[
              Color(0xFFE7F4F1),
              Color(0xFFF4F7F5),
              Color(0xFFFFFFFF),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          top: false,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _bundle == null
                  ? const Center(child: Text('No history could be loaded.'))
                  : Column(
                      children: <Widget>[
                        if (_bundle!.statusMessage != null) ...<Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                            child: _HistoryStatusBanner(
                              message: _bundle!.statusMessage!,
                            ),
                          ),
                        ],
                        if (_bundle!.usedCachedMetrics) ...<Widget>[
                          const Padding(
                            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                            child: _HistoryCacheBanner(),
                          ),
                        ],
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                          child: TabBar(
                            controller: _tabController,
                            isScrollable: true,
                            tabAlignment: TabAlignment.start,
                            labelStyle: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                            tabs: HistoryMetricKey.values.map((key) {
                              final metric = _bundle!.metrics[key];
                              return Tab(text: metric?.tabLabel ?? _fallbackTabLabel(key));
                            }).toList(),
                          ),
                        ),
                        Expanded(
                          child: TabBarView(
                            controller: _tabController,
                            children: HistoryMetricKey.values.map((key) {
                              final metric = _bundle!.metrics[key] ??
                                  _emptyMetric(key, _bundle!.lookbackDays);
                              return _MetricHistoryView(
                                metric: metric,
                                lookbackDays: _bundle!.lookbackDays,
                                selectedWindowDays: _selectedWindowDays,
                                onRefresh: _loadHistory,
                                onWindowChanged: (days) {
                                  setState(() {
                                    _selectedWindowDays = days;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }

  String _fallbackTabLabel(HistoryMetricKey key) {
    switch (key) {
      case HistoryMetricKey.heartRate:
        return 'Heart';
      case HistoryMetricKey.bloodOxygen:
        return 'SpO2';
      case HistoryMetricKey.bloodPressure:
        return 'BP';
      case HistoryMetricKey.temperature:
        return 'Temp';
      case HistoryMetricKey.bloodGlucose:
        return 'Glucose';
      case HistoryMetricKey.exercise:
        return 'Exercise';
      case HistoryMetricKey.calories:
        return 'Calories';
      case HistoryMetricKey.distance:
        return 'Distance';
      case HistoryMetricKey.nutrition:
        return 'Nutrition';
      case HistoryMetricKey.sleep:
        return 'Sleep';
      case HistoryMetricKey.weight:
        return 'Weight';
      case HistoryMetricKey.bodyFat:
        return 'Body Fat';
      case HistoryMetricKey.bmr:
        return 'BMR';
      case HistoryMetricKey.height:
        return 'Height';
    }
  }

  HistoryMetricData _emptyMetric(HistoryMetricKey key, int lookbackDays) {
    return HistoryMetricData(
      key: key,
      label: _fallbackTabLabel(key),
      tabLabel: _fallbackTabLabel(key),
      unit: '',
      records: const <HistoryRecord>[],
      chartSamples: const <VitalSample>[],
      summaryValue: '--',
      summaryDetail: 'No records were found in the last $lookbackDays days.',
      emptyMessage: 'No records were found in the last $lookbackDays days.',
    );
  }
}

class _MetricHistoryView extends StatelessWidget {
  const _MetricHistoryView({
    required this.metric,
    required this.lookbackDays,
    required this.selectedWindowDays,
    required this.onRefresh,
    required this.onWindowChanged,
  });

  final HistoryMetricData metric;
  final int lookbackDays;
  final int selectedWindowDays;
  final Future<void> Function() onRefresh;
  final ValueChanged<int> onWindowChanged;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final cutoff = now.subtract(Duration(days: selectedWindowDays));
    final filteredRecords = metric.records
        .where((record) => record.end.isAfter(cutoff))
        .toList()
      ..sort((left, right) => right.end.compareTo(left.end));
    final filteredSamples = filteredRecords.reversed
        .map((record) => record.toSample())
        .where(
          (sample) => sample.primaryValue != null || sample.secondaryValue != null,
        )
        .toList();
    final latestRecord = filteredRecords.isNotEmpty ? filteredRecords.first : null;
    final latestLabel = latestRecord == null
        ? 'No recent records in this window'
        : 'Latest ${DateFormat('MMM d, h:mm a').format(latestRecord.end)}';

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: <Widget>[
          _HistoryHeaderCard(
            metric: metric,
            latestLabel: latestLabel,
            selectedWindowDays: selectedWindowDays,
            lookbackDays: lookbackDays,
            onWindowChanged: onWindowChanged,
            chartSamples: filteredSamples,
          ),
          const SizedBox(height: 16),
          _RecordsCard(
            metric: metric,
            filteredRecords: filteredRecords,
            selectedWindowDays: selectedWindowDays,
          ),
        ],
      ),
    );
  }
}

class _HistoryHeaderCard extends StatelessWidget {
  const _HistoryHeaderCard({
    required this.metric,
    required this.latestLabel,
    required this.selectedWindowDays,
    required this.lookbackDays,
    required this.onWindowChanged,
    required this.chartSamples,
  });

  final HistoryMetricData metric;
  final String latestLabel;
  final int selectedWindowDays;
  final int lookbackDays;
  final ValueChanged<int> onWindowChanged;
  final List<VitalSample> chartSamples;

  @override
  Widget build(BuildContext context) {
    final accent = _accentForMetric(metric.key);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE2E8E5)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x120B1F1E),
            blurRadius: 18,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      metric.label,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF132725),
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      metric.summaryDetail,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: const Color(0xFF60717C),
                            height: 1.45,
                          ),
                    ),
                  ],
                ),
              ),
              if (metric.usedCachedRecords)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F1E8),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Cached',
                    style: TextStyle(
                      color: Color(0xFF8A6A26),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            metric.summaryValue,
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: Color(0xFF132725),
              height: 1,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            latestLabel,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: const Color(0xFF60717C),
                ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <int>{7, 14, lookbackDays}.map((days) {
              return ChoiceChip(
                label: Text('$days days'),
                selected: selectedWindowDays == days,
                onSelected: (_) => onWindowChanged(days),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          if (chartSamples.length >= 2)
            TrendChart(
              samples: chartSamples,
              color: accent,
              height: 180,
            )
          else
            Container(
              height: 180,
              decoration: BoxDecoration(
                color: const Color(0xFFF7FAF8),
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: Text(
                metric.emptyMessage,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: const Color(0xFF60717C),
                      height: 1.45,
                    ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RecordsCard extends StatelessWidget {
  const _RecordsCard({
    required this.metric,
    required this.filteredRecords,
    required this.selectedWindowDays,
  });

  final HistoryMetricData metric;
  final List<HistoryRecord> filteredRecords;
  final int selectedWindowDays;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE2E8E5)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x120B1F1E),
            blurRadius: 18,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Records',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF132725),
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'Showing ${filteredRecords.length} records from the last $selectedWindowDays days.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF60717C),
                  height: 1.45,
                ),
          ),
          const SizedBox(height: 14),
          if (filteredRecords.isEmpty)
            Text(
              metric.emptyMessage,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF60717C),
                    height: 1.45,
                  ),
            )
          else
            ...filteredRecords.map(
              (record) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _RecordTile(record: record),
              ),
            ),
        ],
      ),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.record});

  final HistoryRecord record;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FAF8),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFF0D4C4A).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.timeline_rounded,
              color: Color(0xFF0D4C4A),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  record.displayValue,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF132725),
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormat('EEE, MMM d · h:mm a').format(record.end),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF60717C),
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  record.detail,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF44545F),
                        height: 1.45,
                      ),
                ),
                if (record.sourceName != null && record.sourceName!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    'Source: ${record.sourceName!}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF60717C),
                        ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryStatusBanner extends StatelessWidget {
  const _HistoryStatusBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E8),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF3C284)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.info_outline_rounded, color: Color(0xFFB76A15)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF6B4A1B),
                    height: 1.45,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryCacheBanner extends StatelessWidget {
  const _HistoryCacheBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF2FBF7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFB8DDD1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.history_rounded, color: Color(0xFF167C5A)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Some tabs are showing locally saved history because Health Connect did not return fresh records for every category.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFF2C5B53),
                    height: 1.45,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

Color _accentForMetric(HistoryMetricKey key) {
  switch (key) {
    case HistoryMetricKey.heartRate:
      return const Color(0xFF167C5A);
    case HistoryMetricKey.bloodOxygen:
      return const Color(0xFF1C8A7A);
    case HistoryMetricKey.bloodPressure:
      return const Color(0xFF6A4C93);
    case HistoryMetricKey.temperature:
      return const Color(0xFFB76A15);
    case HistoryMetricKey.bloodGlucose:
      return const Color(0xFFC05621);
    case HistoryMetricKey.exercise:
      return const Color(0xFF2367A2);
    case HistoryMetricKey.calories:
      return const Color(0xFFD97706);
    case HistoryMetricKey.distance:
      return const Color(0xFF0F766E);
    case HistoryMetricKey.nutrition:
      return const Color(0xFF4D7C0F);
    case HistoryMetricKey.sleep:
      return const Color(0xFF4338CA);
    case HistoryMetricKey.weight:
      return const Color(0xFF4B5563);
    case HistoryMetricKey.bodyFat:
      return const Color(0xFFBE185D);
    case HistoryMetricKey.bmr:
      return const Color(0xFF9A3412);
    case HistoryMetricKey.height:
      return const Color(0xFF155E75);
  }
}
