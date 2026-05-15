import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/history_model.dart';
import '../models/vital_model.dart';
import 'history_screen.dart';
import '../services/health_service.dart';
import '../widgets/vital_card.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final HealthService _healthService = HealthService();

  HealthDashboardData? _dashboardData;
  bool _isLoading = true;
  bool _isSharing = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _isLoading = true;
    });

    final data = await _healthService.fetchDashboardData();

    if (!mounted) {
      return;
    }

    setState(() {
      _dashboardData = data;
      _isLoading = false;
    });
  }

  Future<void> _openHealthConnect() async {
    await _healthService.openOrInstallHealthConnect();
  }

  Future<void> _shareCaregiverReport(
    CaregiverShareRange range,
  ) async {
    if (_isSharing) {
      return;
    }

    setState(() {
      _isSharing = true;
    });

    try {
      await _healthService.shareCaregiverReport(range: range);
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

  Future<void> _openShareOptions() async {
    final selectedRange = await showModalBottomSheet<CaregiverShareRange>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.bolt_rounded),
                  title: const Text('Share Recent Snapshot'),
                  subtitle: const Text('Export the latest records from roughly the last 6 hours.'),
                  onTap: () => Navigator.of(context).pop(CaregiverShareRange.recent),
                ),
                ListTile(
                  leading: const Icon(Icons.today_rounded),
                  title: const Text('Share Daily Summary'),
                  subtitle: const Text('Export the records collected in the last 24 hours.'),
                  onTap: () => Navigator.of(context).pop(CaregiverShareRange.daily),
                ),
                ListTile(
                  leading: const Icon(Icons.calendar_month_rounded),
                  title: const Text('Share 30-Day Export'),
                  subtitle: const Text('Export the broader caregiver report for the last 30 days.'),
                  onTap: () => Navigator.of(context).pop(CaregiverShareRange.monthly),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selectedRange == null) {
      return;
    }

    await _shareCaregiverReport(selectedRange);
  }

  Future<void> _openHistory([HistoryMetricKey? initialMetric]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => HistoryScreen(
          healthService: _healthService,
          initialMetric: initialMetric ?? HistoryMetricKey.heartRate,
        ),
      ),
    );
  }

  HistoryMetricKey _historyKeyForVital(VitalType type) {
    switch (type) {
      case VitalType.heartRate:
        return HistoryMetricKey.heartRate;
      case VitalType.bloodOxygen:
        return HistoryMetricKey.bloodOxygen;
      case VitalType.bloodPressure:
        return HistoryMetricKey.bloodPressure;
      case VitalType.temperature:
        return HistoryMetricKey.temperature;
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
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                    children: <Widget>[
                      _buildHeroCard(context),
                      const SizedBox(height: 16),
                      if (_dashboardData != null) ...<Widget>[
                        _buildSummaryCard(context, _dashboardData!),
                        const SizedBox(height: 16),
                      ],
                      if (_dashboardData?.hasError ?? false) ...<Widget>[
                        _buildErrorCard(context, _dashboardData!.errorMessage!),
                        const SizedBox(height: 16),
                      ],
                      if (_dashboardData?.showEmptyState ?? false) ...<Widget>[
                        _buildEmptyStateCard(context, _dashboardData!),
                        const SizedBox(height: 16),
                      ],
                      ...?_dashboardData?.vitals.map(
                        (vital) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: VitalCard(
                            vital: vital,
                            onTap: () => _openHistory(_historyKeyForVital(vital.type)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildFooterNote(context),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildHeroCard(BuildContext context) {
    final data = _dashboardData;
    final lastSync = data == null
        ? 'Waiting for sync'
        : DateFormat('MMM d, h:mm a').format(data.fetchedAt);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0D4C4A),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Samsung Watch Digital Twin',
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w700,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Reads synced Samsung Health data through Health Connect and turns it into a simple monitoring dashboard.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.84),
              fontSize: 14,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              _InfoPill(
                label: 'Health Connect',
                value: data?.connectionStatusLabel.toUpperCase() ?? 'UNKNOWN',
              ),
              _InfoPill(
                label: 'Last refresh',
                value: lastSync,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Column(
            children: <Widget>[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _refresh,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF1B24A),
                    foregroundColor: const Color(0xFF173230),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Refresh Vitals'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _openHealthConnect,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.health_and_safety_outlined),
                  label: Text(
                    data?.healthConnectActionLabel ?? 'Open Health Connect',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(BuildContext context, String message) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E8),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF3C284)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.info_outline_rounded, color: Color(0xFFB76A15)),
          ),
          const SizedBox(width: 12),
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

  Widget _buildEmptyStateCard(
    BuildContext context,
    HealthDashboardData dashboardData,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF2FBF7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFB8DDD1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.sync_problem_rounded, color: Color(0xFF167C5A)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'No Health Connect Records Found',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF18443E),
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  dashboardData.emptyStateMessage ??
                      'No synced health records were found.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF2C5B53),
                        height: 1.45,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(
    BuildContext context,
    HealthDashboardData dashboardData,
  ) {
    final latestMeasurement = dashboardData.latestMeasurementAt == null
        ? 'No live records yet'
        : DateFormat('MMM d, h:mm a').format(dashboardData.latestMeasurementAt!);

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
            'Sync Summary',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF132725),
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'A quick snapshot of what Health Connect returned for this refresh.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF60717C),
                  height: 1.45,
                ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              _SummaryPill(
                label: 'Synced vitals',
                value: '${dashboardData.syncedCount}',
                accentColor: const Color(0xFF167C5A),
              ),
              _SummaryPill(
                label: 'Unavailable',
                value: '${dashboardData.unavailableCount}',
                accentColor: const Color(0xFF6D7882),
              ),
              _SummaryPill(
                label: 'History window',
                value: '${dashboardData.lookbackDays} days',
                accentColor: const Color(0xFF0D4C4A),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Latest record: $latestMeasurement',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: const Color(0xFF60717C),
                  height: 1.4,
                ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openHistory,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0D4C4A),
                side: const BorderSide(color: Color(0xFFBFD1CB)),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.insights_rounded),
              label: const Text('Open Full 30-Day History'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isSharing ? null : _openShareOptions,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0D4C4A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: _isSharing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.share_rounded),
              label: Text(
                _isSharing ? 'Preparing Export...' : 'Share Caregiver Report',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterNote(BuildContext context) {
    return Text(
      'This sample depends on whatever Samsung Health has already synchronized into Health Connect. It currently checks the most recent 30 days of records. Threshold badges are only for prototype monitoring and should not be treated as clinical advice.',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: const Color(0xFF60717C),
            height: 1.5,
          ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.value,
    required this.accentColor,
  });

  final String label;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: accentColor.withValues(alpha: 0.8),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: accentColor,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
