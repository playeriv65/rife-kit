import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../model/action.dart';
import '../model/found_player.dart';
import '../model/smoothing.dart';
import '../ports/engines.dart';
import '../ports/rife.dart';
import 'models.dart';
import 'preferences.dart';
import 'speed_test.dart';

/// What a check of a player found: so many new frames, or why there were none.
typedef Checked = ({int newFrames, RifeException? failure});

/// The players of the user on this computer, and new frames in them.
class Players extends ChangeNotifier {
  final Rife _rife;
  final Preferences _preferences;
  final Models _models;
  final SpeedTest _speedTest;

  /// null: there is only this one.
  final Engines? _engines;
  Players(this._rife, this._preferences, this._models, this._speedTest, {this._engines});

  /// The folders of those that have new frames from us. They stay on this computer: only in these is looked for what a newer engine changes.
  static const _ours = 'players';
  List<String> get _known => knownIn(_preferences);
  static List<String> knownIn(Preferences preferences) => (preferences[_ours] as List? ?? const []).cast();

  /// The engine, by its version, that made no new frames in a player, by its folder. That player has the engine that came with this program.
  static const _refused = 'playersRefused';
  Json get _refusals => {...?_preferences[_refused] as Json?};

  /// null before the first look.
  List<FoundPlayer>? get all => _all;
  List<FoundPlayer>? _all;

  /// Folders that the user has shown, where nobody would look.
  final Set<String> _shown = {};

  /// Whether nothing was found in the last one.
  bool get nothingThere => _nothingThere;
  bool _nothingThere = false;

  /// Why the list could not be made.
  RifeException? get failure => _failure;
  RifeException? _failure;

  final Map<String, Checked> _checked = {};
  Checked? checkOf(FoundPlayer player) => _checked[player.id];

  /// The folder of the player that something is being done with.
  String? get busy => _busy;
  String? _busy;

  Future<void> look() async {
    try {
      final found = <String, FoundPlayer>{};
      for (final folder in [null, ..._shown]) {
        for (final player in await _list(folder)) {
          found[player.id] = player;
        }
      }
      _all = [...found.values];
      _preferences[_ours] = {
        ..._known.where((id) => !found.containsKey(id)),
        for (final player in found.values)
          if (player.setup != null) player.id,
      }.toList();
      _failure = null;
    } on RifeException catch (e) {
      _failure = e;
    }
    notifyListeners();
  }

  Future<void> lookIn(String folder) async {
    try {
      _nothingThere = (await _list(folder)).isEmpty;
      if (!_nothingThere) _shown.add(folder);
    } on RifeException {
      _nothingThere = true;
    }
    await look();
  }

  Future<List<FoundPlayer>> _list(String? folder) async => [
    for (final item in ((await _rife.run('player.list', {'folder': ?folder}))['items']! as List).cast<Json>())
      FoundPlayer.fromJson(item),
  ];

  Map<String, Object> _arguments(String player, String level, {required bool always}) => {
    'player': player,
    'model': ?_models.current?.id,
    'level': level,
    'start': always ? 'always' : 'key',
    if (_speedTest.measured case final sizes when sizes.isNotEmpty) 'known': jsonEncode(sizes),
  };

  /// Puts the engine of this start into [player]. If it makes no new frames there, the one that came with this program takes its place again.
  Future<void> _put(String player, Map<String, Object> arguments) async {
    await _rife.run('player.setup', arguments);
    final first = _engines?.first;
    try {
      await _check(player);
      if (_refusals.containsKey(player)) _preferences[_refused] = _refusals..remove(player);
    } on RifeException catch (e) {
      if (first == null || !const {'plugin_not_loaded', 'no_new_frames', 'player_failed'}.contains(e.code)) rethrow;
      await first.run('player.setup', arguments);
      _preferences[_refused] = _refusals..[player] = _engines!.running;
      await _check(player);
    }
  }

  /// Brings the engine of this start into the players that were set up with an older one, as they were set up. One that runs waits for the next start.
  Future<void> renew() async {
    if (_known.isEmpty) return;
    await _speedTest.known;
    for (final id in _known) {
      if (_busy != null || _disposed) return;
      _busy = id;
      notifyListeners();
      try {
        for (final player in await _list(id)) {
          if (player.setup case final setup?
              when player.state == SetupState.update &&
                  !player.running &&
                  (_engines == null || _refusals[player.id] != _engines.running)) {
            final model = _models.all.where((model) => model.id == setup.model).firstOrNull;
            final saved = savedLevel(setup.level);
            final known = model?.levelNames.contains(saved.replaceFirst(RegExp('^max-'), '')) == true;
            final level = known || Preset.of(saved) != null ? saved : Preset.balanced.name;
            await _put(player.id, {..._arguments(player.id, level, always: setup.always), 'model': setup.model});
          }
        }
      } on RifeException {
        // LoggedRife has written why; the page of the players shows how it stands
      }
      _busy = null;
      notifyListeners();
    }
  }

  /// What setting it up would change; nothing is written.
  Future<List<FileChange>> planSetup(FoundPlayer player, Preset preset, {required bool always}) async =>
      FileChange.listOf(
        await _rife.run('player.setup', _arguments(player.id, preset.name, always: always), dryRun: true),
      );

  Future<List<FileChange>> planRestore(FoundPlayer player) async =>
      FileChange.listOf(await _rife.run('player.restore', {'player': player.id}, dryRun: true));

  /// Sets it up and lets it show that it works.
  Future<void> setUp(FoundPlayer player, Preset preset, {required bool always}) => _with(player, () async {
    await _put(player.id, _arguments(player.id, preset.name, always: always));
  });

  Future<void> restore(FoundPlayer player) => _with(player, () => _rife.run('player.restore', {'player': player.id}));

  Future<void> check(FoundPlayer player) => _with(player, () => _check(player.id));

  Future<void> _check(String player) async {
    _speedTest.end(); // it would need the GPU at the same time
    final result = await _rife.run('player.check', {'player': player});
    _checked[player] = (newFrames: result['new_frames']! as int, failure: null);
  }

  Future<void> _with(FoundPlayer player, Future<void> Function() work) async {
    if (_busy != null) return;
    _busy = player.id;
    _checked.remove(player.id);
    notifyListeners();
    try {
      await work();
    } on RifeException catch (e) {
      _checked[player.id] = (newFrames: 0, failure: e);
    }
    _busy = null;
    await look();
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
