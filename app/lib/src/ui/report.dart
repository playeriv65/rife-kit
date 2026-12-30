import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../model/player_status.dart';
import '../ports/files.dart';
import '../state/consent.dart';
import '../state/demo_comparison.dart';
import '../state/devices.dart';
import '../state/error_reports.dart';
import '../state/job_queue.dart';
import '../state/models.dart';
import '../state/playback.dart';
import '../state/reporter.dart';
import '../state/speed_reports.dart';
import '../state/tuning.dart';
import 'labels.dart';
import 'report_sheet.dart';

/// Gives the pages below it the way to send a report. A program that was built without an address for them has none, and its [ReportButton]s are empty.
class Reporting extends InheritedWidget {
  final Reporter? reporter;
  final SpeedReports? speeds;
  final ErrorReports? errors;
  final Consent consent;
  final Files files;
  const Reporting({
    super.key,
    required this.reporter,
    required this.speeds,
    required this.errors,
    required this.consent,
    required this.files,
    required super.child,
  });

  static Reporting? of(BuildContext context) => switch (context.getInheritedWidgetOfExactType<Reporting>()) {
    final reporting? when reporting.reporter != null => reporting,
    _ => null,
  };

  /// It is the same from the start of the program to its end.
  @override
  bool updateShouldNotify(Reporting old) => false;
}

/// "Send report". [about]: the code of the error beside it, or a page; nothing is shown for errors that no report helps with.
class ReportButton extends StatelessWidget {
  final String about;

  /// Another look, for the panels over the film.
  final Widget Function(VoidCallback open, String label)? builder;
  const ReportButton(this.about, {super.key, this.builder});

  /// The look on a page where people search for it.
  static Widget filled(VoidCallback open, String label) =>
      FilledButton.tonalIcon(onPressed: open, icon: const Icon(Icons.outgoing_mail), label: Text(label));

  @override
  Widget build(BuildContext context) {
    final reporting = Reporting.of(context);
    if (reporting == null || ErrorReports.ordinary.contains(about)) return const SizedBox.shrink();
    final label = L10n.of(context).sendReport;
    void open() => ReportDialogs.of(context)?.open(about);
    return builder?.call(open, label) ??
        TextButton.icon(onPressed: open, icon: const Icon(Icons.outgoing_mail), label: Text(label));
  }
}

/// An error in the middle of a page.
class ErrorView extends StatelessWidget {
  final String text;
  final String code;
  const ErrorView(this.text, this.code, {super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Text(text, textAlign: TextAlign.center),
          ReportButton(code),
        ],
      ),
    ),
  );
}

/// Where a report is asked for from outside of the interface, as the log over a web page does, and what to call when its sheet is closed.
typedef AskedReport = ({String about, void Function() closed});

/// Opens the sheet of a report, one at a time, when a person asks for it, and tells [ErrorReports] what has failed.
class ReportDialogs extends StatefulWidget {
  final Stream<AskedReport>? asked;
  final Devices devices;
  final Tuning? tuning;
  final Playback playback;
  final DemoComparison? comparison;
  final JobQueue queue;
  final Models models;
  final Widget child;
  const ReportDialogs({
    super.key,
    required this.asked,
    required this.devices,
    required this.tuning,
    required this.playback,
    required this.comparison,
    required this.queue,
    required this.models,
    required this.child,
  });

  static ReportDialogsState? of(BuildContext context) => context.findAncestorStateOfType<ReportDialogsState>();

  @override
  State<ReportDialogs> createState() => ReportDialogsState();
}

class ReportDialogsState extends State<ReportDialogs> {
  /// null without an address for reports.
  late final Reporting? _reporting = Reporting.of(context);
  late final Listenable _sources = Listenable.merge([
    widget.devices,
    widget.devices.speedTest,
    widget.tuning,
    widget.playback,
    widget.comparison,
    widget.queue,
    widget.models,
    _reporting?.consent,
  ]);
  StreamSubscription<AskedReport>? _outside;

  /// Asked for while a sheet is open.
  final _asked = <AskedReport>[];
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _sources.addListener(_look);
    _outside = widget.asked?.listen((asked) {
      _asked.add(asked);
      _next();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void dispose() {
    _sources.removeListener(_look);
    _outside?.cancel();
    super.dispose();
  }

  void _look() {
    final l10n = L10n.of(context);
    final ReportDialogs(:devices, :tuning, :playback, :comparison, :queue, :models) = widget;
    for (final device in {devices.used, devices.chosen}) {
      final test = device == null ? devices.speedTest : devices.testOf(device);
      if (troubleOf(l10n, devices, device, test) case (:final code, text: _)?) failed(code);
    }
    for (final code in [
      if (_reporting?.reporter?.log.crashed ?? false) ErrorReports.crash,
      playback.error?.code ?? (playback.motion == Motion.failed ? playback.failedCode : null),
      comparison?.error?.code,
      tuning?.failure?.code,
      for (final job in queue.jobs)
        if (job.state case Failed(:final error)) error.code,
      for (final model in models.all) models.error(model)?.code,
    ].nonNulls) {
      failed(code);
    }
  }

  /// The same error is seen again at every change.
  void failed(String code) => _reporting?.errors?.failed(code);

  /// Opens the sheet because a person asks for it. [about]: see [Reporter.collect].
  void open(String about) {
    if (!_open) _show(() => _sheet(about));
  }

  Future<void> _show(Future<void> Function() dialog) async {
    _open = true;
    await dialog();
    _open = false;
    _next();
  }

  /// Opens the next one that waits, not while the page is being built.
  void _next() => scheduleMicrotask(() {
    if (_open || !mounted || _asked.isEmpty) return;
    final (:about, :closed) = _asked.removeAt(0);
    _show(() async {
      await _sheet(about);
      closed();
    });
  });

  Future<void> _sheet(String about) async {
    final Reporting(:reporter!, :files) = _reporting!;
    await reporter.ready();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => ReportSheet(reporter: reporter, files: files, report: reporter.collect(about)),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
