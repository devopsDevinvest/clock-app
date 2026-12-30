import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../language/language_provider.dart';
import '../theme/theme_provider.dart';

/// Hours, OB pay and leave for one month. Used by both admins and workers.
class MonthlySummary extends StatelessWidget {
  final String title;
  final bool hasData;
  final String emptyText;
  final Map<String, dynamic> summary;
  final Object vacationDays;
  final Duration sickLeave;
  final Duration vab;

  const MonthlySummary({
    super.key,
    required this.title,
    required this.hasData,
    required this.emptyText,
    required this.summary,
    required this.vacationDays,
    required this.sickLeave,
    required this.vab,
  });

  static String formatHours(double hours) {
    final minutes = (hours * 60).round();
    return '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')} min';
  }

  double _hours(String key) => (summary[key] as num? ?? 0).toDouble();

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeProvider>().colors;
    final text = context.watch<LanguageProvider>().getText;
    final muted = TextStyle(color: colors['muted'], fontSize: 14);

    if (!hasData) {
      return Card(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(48),
          child: Column(children: [
            Icon(Icons.event_busy_outlined, size: 36, color: colors['muted']),
            const SizedBox(height: 16),
            Text(emptyText, textAlign: TextAlign.center, style: muted),
          ]),
        ),
      );
    }

    final ob = _Section(title: text('overtime_categories'), rows: [
      for (final n in [1, 2, 3])
        _Row(text('ob${n}_time'), formatHours(_hours('ob${n}_time')), colors['workOB$n']!),
    ]);
    final leave = _Section(title: text('leave'), rows: [
      _Row(text('vacation_days'), '$vacationDays ${text('days')}', colors['workVacation']!),
      _Row(text('sick_leave'), formatHours(sickLeave.inMinutes / 60), colors['workSickLeave']!),
      _Row(text('vab_time'), formatHours(vab.inMinutes / 60), colors['workVAB']!),
    ]);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth > 640;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: EdgeInsets.all(wide ? 32 : 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            color: colors['textColor'], fontSize: 16, fontWeight: FontWeight.w600)),
                    SizedBox(height: wide ? 24 : 16),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatHours(_hours('total_time')),
                        style: TextStyle(
                          color: colors['accent'],
                          fontSize: 52,
                          height: 1.1,
                          letterSpacing: -1.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(text('total_hours'), style: muted),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: ob),
                const SizedBox(width: 16),
                Expanded(child: leave),
              ])
            else ...[ob, const SizedBox(height: 16), leave],
          ],
        );
      }),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> rows;

  const _Section({required this.title, required this.rows});

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeProvider>().colors;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(
                    color: colors['textColor'], fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Divider(), rows[i]],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _Row(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeProvider>().colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: TextStyle(color: colors['textColor']))),
        Text(value,
            style: TextStyle(color: colors['textColor'], fontWeight: FontWeight.w600)),
      ]),
    );
  }
}
