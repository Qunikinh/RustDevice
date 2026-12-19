import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rustdevice_bubble/rustdevice_bubble.dart';

void main() {
  testWidgets('sound panel exposes a per-session volume slider',
      (tester) async {
    final changes = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RustDeviceAudioPanel(
            deviceId: '100100101',
            deviceName: 'Pixel 9 Pro',
            platform: 'Android',
            volume: 45,
            onVolumeChanged: changes.add,
          ),
        ),
      ),
    );

    expect(find.byType(Slider), findsOneWidget);
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.value, 45);
    slider.onChanged!(73);
    expect(changes, [73]);
  });

  testWidgets('sound panel remains compatible without volume control',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RustDeviceAudioPanel(
            deviceId: '100100101',
            deviceName: 'Pixel 9 Pro',
            platform: 'Android',
          ),
        ),
      ),
    );
    expect(find.byType(Slider), findsNothing);
    expect(find.text('Pixel 9 Pro'), findsOneWidget);
  });
}
