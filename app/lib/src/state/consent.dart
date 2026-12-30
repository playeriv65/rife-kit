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
  set speeds(bool? on) => _preferences[_speeds] = on;

  /// Reports when something fails.
  bool? get errors => _preferences[_errors] as bool?;
  set errors(bool? on) => _preferences[_errors] = on;

  /// Whether the questions were on the screen once, here or in the installer. They never come again; the settings have both.
  bool get asked => _preferences[_asked] == true;
  void seen() => _preferences[_asked] = true;

  @override
  void dispose() {
    _preferences.removeListener(notifyListeners);
    super.dispose();
  }
}
