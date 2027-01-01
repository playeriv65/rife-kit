import 'package:flutter_test/flutter_test.dart';
import 'package:rife_panel/src/model/action.dart';
import 'package:rife_panel/src/state/preferences.dart';

import '../support/memory_player.dart';

class _Store extends MemoryStore {
  int writes = 0;

  @override
  Future<void> write(Json values) {
    writes++;
    return super.write(values);
  }
}

void main() {
  test('levels that were kept by their old names are read by the new ones', () async {
    final store = _Store()
      ..values = {
        'level': 'all/4',
        'engine': {
          'trial': {'level': '720/4'},
        },
        'speed': {
          'gpu': {
            'sizes': [
              {
                'lines': 2160,
                'items': [
                  {'level': '720/3'},
                  {'level': 'all/4'},
                ],
                'presets': [
                  {'fps': 60, 'quality': '1080/4'},
                ],
              },
            ],
          },
        },
        'sentSpeeds': {
          'gpu': {
            'levels': {'360/3': 2.5},
          },
        },
        'recent': ['720/4', 'balanced'],
      };

    final preferences = await Preferences.load(store);

    expect(store.values['level'], 'full-5');
    expect(preferences['level'], 'full-5');
    expect(preferences['engine'], {
      'trial': {'level': '720-5'},
    });
    expect(preferences['speed'], {
      'gpu': {
        'sizes': [
          {
            'lines': 2160,
            'items': [
              {'level': '720-4'},
              {'level': '2160-5'},
            ],
            'presets': [
              {'fps': 60, 'quality': '1080-5'},
            ],
          },
        ],
      },
    });
    expect(preferences['sentSpeeds'], {
      'gpu': {
        'levels': {'360-4': 2.5},
      },
    });
    expect(preferences['recent'], ['720/4', 'balanced']);
    await Preferences.load(store);
    expect(store.writes, 1);
  });
}
