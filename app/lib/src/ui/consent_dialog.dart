import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import 'consent_parts.dart';
import 'report.dart';
import 'room.dart';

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
  bool _never = false;

  void _answer() {
    widget.reporting.consent.answer(speeds: _speeds, errors: _errors, never: _never);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final ThemeData(:textTheme, :colorScheme) = Theme.of(context);
    final quiet = textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant);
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
            Text(l10n.helpImproveAbout, style: quiet),
            const SizedBox(height: 4),
            Align(alignment: Alignment.centerLeft, child: inLine(SentContentButton(widget.reporting))),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 24, 20),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        // Set apart from the questions, as it is none
        MergeSemantics(
          child: InkWell(
            onTap: () => setState(() => _never = !_never),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.scale(
                  scale: 0.8,
                  child: Checkbox(value: _never, onChanged: (on) => setState(() => _never = on!)),
                ),
                Flexible(child: Text(l10n.dontShowAgain, style: quiet)),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
        FilledButton(onPressed: _answer, child: Text(l10n.goOn)),
      ],
    );
  }
}
