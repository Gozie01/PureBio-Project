import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/vital_model.dart';
import 'trend_chart.dart';

class VitalCard extends StatelessWidget {
  const VitalCard({
    required this.vital,
    this.onTap,
    super.key,
  });

  final VitalReading vital;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = vital.accentColor;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Ink(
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
                  _IconBubble(
                    icon: _iconForVital(vital.type),
                    color: accent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          vital.label,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          vital.measuredLabel,
                          style: const TextStyle(
                            color: Color(0xFF6F7C86),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusChip(
                    label: vital.statusLabel,
                    color: accent,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    vital.displayValue,
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      vital.unit,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF60717C),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (vital.history.isNotEmpty) ...<Widget>[
                TrendChart(
                  samples: vital.history.reversed.toList(),
                  color: accent,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  children: vital.history.take(3).map((sample) {
                    final historyValue = sample.secondaryValue == null
                        ? '${sample.primaryValue?.toStringAsFixed(vital.type == VitalType.temperature ? 1 : 0) ?? '--'} ${vital.unit}'
                        : '${sample.primaryValue?.toStringAsFixed(0) ?? '--'}/${sample.secondaryValue?.toStringAsFixed(0) ?? '--'} ${vital.unit}';

                    return Text(
                      '${DateFormat('EEE h:mm a').format(sample.timestamp)}  $historyValue',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF60717C),
                      ),
                    );
                  }).toList(),
                ),
              ] else
                const Text(
                  'No recent history available yet.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF60717C),
                  ),
                ),
              if (onTap != null) ...<Widget>[
                const SizedBox(height: 14),
                Text(
                  'Tap to view full history',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForVital(VitalType type) {
    switch (type) {
      case VitalType.heartRate:
        return Icons.favorite_rounded;
      case VitalType.bloodOxygen:
        return Icons.air_rounded;
      case VitalType.bloodPressure:
        return Icons.monitor_heart_rounded;
      case VitalType.temperature:
        return Icons.device_thermostat_rounded;
    }
  }
}

class _IconBubble extends StatelessWidget {
  const _IconBubble({
    required this.icon,
    required this.color,
  });

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(icon, color: color),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
