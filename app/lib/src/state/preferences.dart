import 'dart:async';

import 'package:flutter/foundation.dart';

import '../model/action.dart';
import '../model/smoothing.dart';
import '../ports/store.dart';

/// Values that outlive the program, read once at its start.
class Preferences extends ChangeNotifier {
  final Store _store;
  final Json _values;
  Future<void> _writing = Future.value();
  final _outside = StreamController<void>.broadcast(sync: true);
  Preferences._(this._store, this._values, Stream<Json>? changes) {
    changes?.listen((values) {
      _values
        ..clear()
        ..addAll(values);
      _outside.add(null);
      notifyListeners();
    });
  }

  /// [changes]: what others write into the same [store].
  static Future<Preferences> load(Store store, {Stream<Json>? changes}) async {
    final values = await store.read();
    if (_renameLevels(values)) await store.write(values);
    return Preferences._(store, values, changes);
  }

  /// Keep the choice, measured times and the last comparison of engines. Filenames and other settings stay untouched.
  static bool _renameLevels(Json values) {
    var changed = false;
    void field(Json item, String key, [int? lines]) {
      if (item[key] case final String name) {
        final level = savedLevel(name, lines: lines);
        if (name == level) return;
        item[key] = level;
        changed = true;
      }
    }

    field(values, 'level');
    if (values['engine'] case {'trial': final Json trial}) field(trial, 'level', 1080);
    for (final result in (values['speed'] as Json? ?? const {}).values.whereType<Json>()) {
      for (final test in [result, result['before'], result['now']].whereType<Json>()) {
        for (final size in (test['sizes'] as List? ?? const []).whereType<Json>()) {
          final lines = size['lines'] as int?;
          for (final item in (size['items'] as List? ?? const []).whereType<Json>()) {
            field(item, 'level', lines);
          }
          for (final row in (size['presets'] as List? ?? const []).whereType<Json>()) {
            for (final preset in Preset.values) {
              field(row, preset.name, lines);
            }
          }
        }
      }
    }
    for (final sent in (values['sentSpeeds'] as Json? ?? const {}).values.whereType<Json>()) {
      if (sent['levels'] case final Json levels) {
        for (final name in levels.keys.toList()) {
          final level = savedLevel(name, lines: 1080);
          if (name == level) continue;
          levels[level] = levels.remove(name);
          changed = true;
        }
      }
    }
    return changed;
  }

  /// When others have changed something.
  Stream<void> get outside => _outside.stream;

  Object? operator [](String name) => _values[name];

  /// The language of the texts, a code like `en`; null: that of the system.
  String? get chosenLanguage => _values['language'] as String?;
  set chosenLanguage(String? code) => this['language'] = code;
  String get language => chosenLanguage ?? PlatformDispatcher.instance.locale.languageCode;

  /// Done when everything until now is on the disk, or could not be written.
  Future<void> get written => _writing.then((_) {}, onError: (_) {});

  void operator []=(String name, Object? value) {
    _values[name] = value;
    _writing = _writing.then((_) => _store.write(_values));
    notifyListeners();
  }
}
