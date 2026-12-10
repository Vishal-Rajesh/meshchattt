import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshchat/main.dart';
import 'package:meshchat/core/mesh_service.dart';
import 'package:meshchat/core/repository.dart';

void main() {
  testWidgets('Navigation renders with large text', (tester) async {
    late Directory dir;
    late MeshService s;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('meshchat-ui-');
      s = MeshService(
        Repository(dir, await AesGcm.with256bits().newSecretKey()),
      );
      await s.init(nativeRadio: false);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: Home(service: s),
      ),
    );
    await tester.pump();
    expect(find.text('Stay close. Stay connected.'), findsOneWidget);
    for (final label in ['Nearby', 'Connect', 'Files', 'Settings', 'Chat']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await s.shutdown();
      await dir.delete(recursive: true);
    });
  });
}
