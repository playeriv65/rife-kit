import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../state/engine_updates.dart';

/// Whether the engine updates itself, and what the last newer one came to.
class EngineSwitch extends StatelessWidget {
  final EngineUpdates updates;
  const EngineSwitch(this.updates, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
      final l10n = L10n.of(context);
      return SwitchListTile(
        title: Text(l10n.updateEngine),
        subtitle: Text(
          [
            // Else the next line says it
            if (updates.version case final version? when updates.last?.version != version) l10n.engineVersion(version),
            if (updates.last case final last?) _text(l10n, last),
            l10n.engineCheck,
          ].join('\n'),
        ),
        value: updates.automatic,
        onChanged: (on) => updates.automatic = on,
        contentPadding: EdgeInsets.zero,
      );
    },
  );

  String _text(L10n l10n, EngineTrial last) {
    final said = switch (last.reason) {
      null when last.version == updates.version => l10n.engineUpdated(last.before, last.version),
      null => l10n.engineNextStart(last.version),
      'wrong_picture' => l10n.engineWrong(last.version, last.before),
      'slower' => l10n.engineSlower(last.version, last.before),
      _ => l10n.engineFailed(last.version, last.before),
    };
    return switch (last) {
      EngineTrial(:final beforeMs?, :final afterMs?) =>
        '$said\n${l10n.engineTimes(beforeMs.toStringAsFixed(2), afterMs.toStringAsFixed(2))}',
      _ => said,
    };
  }
}
