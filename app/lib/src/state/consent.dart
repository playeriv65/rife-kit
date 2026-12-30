import 'package:flutter/foundation.dart';

import 'preferences.dart';

/// What a person has said about sending something. null: no answer, and then nothing is sent.
class Consent extends ChangeNotifier {
  final Preferences _preferences;
  Consent(this._preferences) {
    _preferences.addListener(notifyListeners);
  }

  /// The installer for Windows writes the same names (windows/installer/rife_kit.iss).
  static const _speeds = 'sendSpeeds', _errors = 'sendErrors', _asked = 'asked';

  /// The results of speed tests.
  bool? get speeds => _preferences[_speeds] as bool?;
  set speeds(bool? on) {
    _preferences[_speeds] = on;
    _preferences[_asked] = true;
  }

  /// Reports when something fails.
  bool? get errors => _preferences[_errors] as bool?;
  set errors(bool? on) {
    _preferences[_errors] = on;
    _preferences[_asked] = true;
  }

  /// Whether there is an answer, from the questions of the start, the installer or the settings. Then the questions never come again.
  bool get asked => _preferences[_asked] == true;

  /// What the questions of the start came to. With neither yes nor [never] they come at the next start once more.
  void answer({required bool speeds, required bool errors, required bool never}) {
    _preferences[_speeds] = speeds;
    _preferences[_errors] = errors;
    if (speeds || errors || never) _preferences[_asked] = true;
  }

  @override
  void dispose() {
    _preferences.removeListener(notifyListeners);
    super.dispose();
  }
}
