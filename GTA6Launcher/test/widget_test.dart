import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gta6_launcher/config/gta6_launcher_config.dart';

void main() {
  test('launcherColor parses Firestore hex safely', () {
    expect(launcherColor('6D5EF7', Colors.black), const Color(0xFF6D5EF7));
    expect(launcherColor('#00C2A8', Colors.black), const Color(0xFF00C2A8));
    expect(launcherColor('nope', Colors.black), Colors.black);
  });

  test('grouped boxes decode from a Firestore-shaped map', () {
    final group = LauncherGroup.fromMap({
      'id': 'play',
      'label': 'Play',
      'icon': 'play',
      'boxes': [
        {
          'id': 'continue',
          'label': 'Continue',
          'action': 'launch_game',
          'extra': {'mode': 'continue'},
        },
      ],
    });
    expect(group.boxes.single.action, 'launch_game');
    expect(group.boxes.single.extra['mode'], 'continue');
  });
}
