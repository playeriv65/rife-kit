import 'package:flutter_test/flutter_test.dart';
import 'package:rife_panel/src/state/preferences.dart';

import '../support/memory_player.dart';

void main() {
  test('levels that were kept by their old names are read by the new ones', () async {
    final store = MemoryStore()
      ..values = {
        'level': 'all/4',
        'speed': {
          'gpu': {
            'sizes': [
              {
                'items': [
                  {'level': '720/3'},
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
        'recent': ['/films/720/4', 'balanced'],
      };

    final preferences = await Preferences.load(store);

    expect(preferences['level'], 'full-5');
    expect(preferences['speed'], {
      'gpu': {
        'sizes': [
          {
            'items': [
              {'level': '720-4'},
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
    expect(preferences['recent'], ['/films/720/4', 'balanced']);
  });
}
