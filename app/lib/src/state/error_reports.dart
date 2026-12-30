import '../ports/reports.dart';
import 'consent.dart';
import 'preferences.dart';
import 'reporter.dart';

/// Sends a report by itself when something fails, once a person has said yes to that.
class ErrorReports {
  final Reporter reporter;
  final Consent _consent;
  final Preferences _preferences;
  final DateTime Function() _clock;
  ErrorReports(this.reporter, this._consent, this._preferences, {this._clock = DateTime.now});

  static const _perDay = 3;

  /// Under which name [Preferences] keeps the day and the codes that were sent on it.
  static const _sent = 'sentErrors';

  /// The code of a start of the program that did not come to its end.
  static const crash = 'crash';

  /// What the person can mend alone, or knows already.
  static const ordinary = {
    ...{
      'output_exists',
      'rate_reached',
      'dolby_vision_only',
      'input_missing',
      'output_unwritable',
      'disk_full',
      'no_connection',
      'cancelled',
    },
    ...{
      'curl_missing',
      'ffmpeg_missing',
      'not_readable',
      'program_too_old',
      'device_busy',
      'codec_unknown',
      'sound_unknown',
    },
    ...{'unknown_format', 'not_a_video', 'untrusted', 'no_model'},
  };

  /// Those of this start. One that did not arrive is not tried again before the next.
  final _tried = <String>{};

  /// [code]: of the error, which may be told again and again. Each goes once a day, and few in all.
  Future<void> failed(String code) async {
    if (_consent.errors != true || ordinary.contains(code) || !_tried.add(code)) return;
    await null; // a page may be being built
    final day = _clock().toIso8601String().substring(0, 10);
    List<Object?> sent() => switch (_preferences[_sent]) {
      {'day': final String of, 'codes': final List<Object?> codes} when of == day => codes,
      _ => const [],
    };
    if (sent().contains(code) || sent().length >= _perDay) return;
    // Before it goes, because errors come in groups
    _preferences[_sent] = {
      'day': day,
      'codes': [...sent(), code],
    };
    await reporter.ready();
    if (_consent.errors != true) return;
    try {
      await reporter.sendItself(code);
    } on ReportException {
      _preferences[_sent] = {
        'day': day,
        'codes': [...sent()]..remove(code),
      };
    }
  }
}
