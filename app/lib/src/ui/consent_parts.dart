import 'dart:convert';

import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import 'report.dart';
import 'room.dart';

/// The switches in the settings; nothing in a program without an address for reports.
class ConsentSwitches extends StatelessWidget {
  const ConsentSwitches({super.key});

  @override
  Widget build(BuildContext context) {
    final reporting = Reporting.of(context);
    if (reporting == null) return const SizedBox.shrink();
    final l10n = L10n.of(context);
    final consent = reporting.consent;
    return ListenableBuilder(
      listenable: consent,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            title: Text(l10n.sendSpeeds),
            value: consent.speeds == true,
            onChanged: (on) => consent.speeds = on,
            contentPadding: EdgeInsets.zero,
          ),
          SwitchListTile(
            title: Text(l10n.sendErrors),
            value: consent.errors == true,
            onChanged: (on) => consent.errors = on,
            contentPadding: EdgeInsets.zero,
          ),
          Text(l10n.neverSent, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          inLine(SentContentButton(reporting)),
        ],
      ),
    );
  }
}

/// Opens what is sent, as it would be now.
class SentContentButton extends StatelessWidget {
  final Reporting reporting;
  const SentContentButton(this.reporting, {super.key});

  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: () => _open(context), child: Text(L10n.of(context).sentContent));

  Future<void> _open(BuildContext context) async {
    final Reporting(:speeds!, :reporter!) = reporting;
    await reporter.ready();
    if (!context.mounted) return;
    String text(Object? value) => const JsonEncoder.withIndent('  ').convert(value);
    final speed = speeds.contentOf(speeds.test);
    final report = reporter.collectItself('example'), log = report.remove('log')! as String;
    final error = const LineSplitter().convert('${text(report)}\n\n$log');
    await showDialog<void>(
      context: context,
      builder: (context) {
        final l10n = L10n.of(context);
        final ThemeData(:textTheme, :colorScheme) = Theme.of(context);
        final quiet = textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant);
        final title = textTheme.titleMedium;
        final lines = [
          Text(l10n.whereItGoes),
          const SizedBox(height: 20),
          Text(l10n.speedResults, style: title),
          if (speed == null) Text(l10n.notMeasured, style: quiet) else Text(text(speed), style: quiet),
          const SizedBox(height: 20),
          Text(l10n.errorReport, style: title),
        ];
        return AlertDialog(
          insetPadding: const EdgeInsets.all(16),
          title: Text(l10n.sentContent),
          content: SizedBox(
            width: 640,
            height: 640,
            child: SelectionArea(
              // Only the lines that are seen: a log has thousands
              child: ListView.builder(
                itemCount: lines.length + error.length,
                itemBuilder: (context, i) => i < lines.length ? lines[i] : Text(error[i - lines.length], style: quiet),
              ),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close))],
        );
      },
    );
  }
}
