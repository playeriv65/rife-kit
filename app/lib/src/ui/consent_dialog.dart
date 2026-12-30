import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import 'consent_parts.dart';
import 'report.dart';

/// The two questions of the first start. What is not ticked is not sent; [Reporting.consent] hears of the ticks only with the button.
class ConsentDialog extends StatefulWidget {
  final Reporting reporting;
  const ConsentDialog(this.reporting, {super.key});

  @override
  State<ConsentDialog> createState() => _ConsentDialogState();
}

class _ConsentDialogState extends State<ConsentDialog> {
  /// Empty, unless somebody has said yes in an earlier version.
  late bool _speeds = widget.reporting.consent.speeds == true, _errors = widget.reporting.consent.errors == true;

  void _answer() {
    widget.reporting.consent
      ..speeds = _speeds
      ..errors = _errors;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final ThemeData(:textTheme, :colorScheme) = Theme.of(context);
    Widget box(String text, bool ticked, ValueChanged<bool> onChanged) => CheckboxListTile(
      title: Text(text),
      value: ticked,
      onChanged: (on) => setState(() => onChanged(on!)),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      horizontalTitleGap: 4,
      hoverColor: Colors.transparent,
    );
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.all(16),
      titleTextStyle: textTheme.titleLarge,
      title: Text(l10n.helpImprove),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      content: SizedBox(
        width: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The boxes, not the room around them, stand in line with the title
            Transform.translate(
              offset: const Offset(-10, 0),
              child: Column(
                children: [
                  box(l10n.sendSpeeds, _speeds, (on) => _speeds = on),
                  box(l10n.sendErrors, _errors, (on) => _errors = on),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(l10n.helpImproveAbout, style: textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 24, 20),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        SentContentButton(widget.reporting),
        FilledButton(onPressed: _answer, child: Text(l10n.goOn)),
      ],
    );
  }
}
