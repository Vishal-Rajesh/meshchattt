import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshchat/core/mesh_service.dart';
import 'package:meshchat/core/protocol.dart';
import 'package:meshchat/core/repository.dart';
import 'package:meshchat/ui/direct_messages.dart';
import 'package:meshchat/ui/voice_messages.dart';
import 'package:meshchat/ui/presentation.dart' show meshLightTheme;
import 'core_test.dart' show node, pair, eventually;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Voice notes require consent, verify bytes and survive restart encrypted',
    () async {
      final sender = await node();
      final receiver = await node();
      await pair(sender, receiver);
      final audio = Uint8List.fromList(List.generate(70000, (i) => i % 251));
      await sender.offerFile(
        receiver.identity.id,
        'Voice-test.m4a',
        audio,
        voiceDurationMs: 2300,
      );
      await eventually(() => receiver.transfers.isNotEmpty);
      final incoming = receiver.transfers.values.single;
      final id = incoming['id'] as String;
      expect(incoming['durationMs'], 2300);
      expect(incoming['kind'], 'voice');
      expect(incoming['status'], 'Awaiting your approval');
      await expectLater(receiver.exportFile(id), throwsFormatException);
      expect(await sender.exportFile(id), audio);
      expect(
        directHistory(receiver, sender.identity.id).single['body'],
        'Voice message',
      );
      await receiver.approveFile(id, true);
      await eventually(() => incoming['status'] == 'Verified');
      await eventually(() => sender.transfers[id]?['status'] == 'Verified');
      expect(await receiver.exportFile(id), audio);
      expect(await File(incoming['path']).readAsBytes(), isNot(audio));
      for (final original in [sender, receiver]) {
        final restored = MeshService(
          Repository(original.repository.directory, original.repository.key),
        );
        await restored.init(nativeRadio: false);
        expect(await restored.exportFile(id), audio);
        expect(
          directHistory(
            restored,
            original == sender ? receiver.identity.id : sender.identity.id,
          ).single['time'],
          isA<int>(),
        );
        await restored.shutdown();
      }
    },
  );

  test('Voice manifests reject invalid duration and format', () {
    final manifest = <String, dynamic>{
      'name': 'Voice.m4a',
      'size': 0,
      'hash': digest(Uint8List(0)),
      'count': 0,
      'kind': 'voice',
      'durationMs': 1200,
    };
    validateManifest(manifest);
    for (final bad in [0, -1, 60001, '1200', null]) {
      expect(
        () => validateManifest({...manifest, 'durationMs': bad}),
        throwsFormatException,
      );
    }
    expect(
      () => validateManifest({...manifest, 'name': 'Voice.txt'}),
      throwsFormatException,
    );
  });

  testWidgets(
    'Recording is reviewed before sending through the real voice callback',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final calls = <String>[];
      final audio = Uint8List.fromList([1, 2, 3, 4]);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        voiceChannel,
        (call) async {
          calls.add(call.method);
          if (call.method == 'stop') return audio;
          if (call.method == 'play') return 1400;
          if (call.method == 'position') {
            return {'playing': false, 'position': 0};
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          voiceChannel,
          null,
        ),
      );
      Uint8List? sentAudio;
      int? sentDuration;
      await tester.pumpWidget(
        MaterialApp(
          theme: meshLightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => IconButton(
                tooltip: 'Record voice message',
                icon: const Icon(Icons.mic),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => VoiceRecorderSheet(
                    onSend: (bytes, duration) async {
                      sentAudio = bytes;
                      sentDuration = duration;
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Record voice message'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start recording'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 850)),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Stop recording'));
      await tester.pumpAndSettle();
      expect(find.text('Send voice message'), findsOneWidget);
      expect(sentAudio, isNull);
      await tester.tap(find.byTooltip('Play voice message'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send voice message'));
      await tester.pumpAndSettle();
      expect(sentAudio, audio);
      expect(sentDuration, inInclusiveRange(700, 60000));
      expect(calls, containsAllInOrder(['start', 'stop', 'play']));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets('Denied microphone access leaves a recoverable recorder', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      voiceChannel,
      (call) async {
        if (call.method == 'start') {
          throw PlatformException(
            code: 'PERMISSION',
            message: 'Microphone access denied.',
          );
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        voiceChannel,
        null,
      ),
    );
    var sent = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VoiceRecorderSheet(onSend: (_, _) async => sent = true),
        ),
      ),
    );
    await tester.tap(find.text('Start recording'));
    await tester.pumpAndSettle();
    expect(find.text('Microphone access denied.'), findsOneWidget);
    expect(find.text('Start recording'), findsOneWidget);
    expect(sent, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
