import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../model/action.dart';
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
        ..addAll(_renamed(values));
      _outside.add(null);
      notifyListeners();
    });
  }

  /// [changes]: what others write into the same [store].
  static Future<Preferences> load(Store store, {Stream<Json>? changes}) async =>
      Preferences._(store, _renamed(await store.read()), changes);

  /// Levels were written `720/4` before, by the index of the last block. What was kept so, as a value or as a name, is read as `720-5`: the program refuses the
  /// old form.
  static Json _renamed(Json values) => jsonDecode(
    jsonEncode(values).replaceAllMapped(
      RegExp(r'"(max-)?(\d{3,4}|all)/([34])"'),
      (old) => '"${old[1] ?? ''}${old[2] == 'all' ? 'full' : old[2]}-${int.parse(old[3]!) + 1}"',
    ),
  ) as Json;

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
