import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshchat/core/mesh_service.dart';
import 'package:meshchat/core/repository.dart';
import 'package:meshchat/main.dart';
import 'package:meshchat/ui/demo_store.dart';
import 'package:meshchat/ui/direct_messages.dart';
import 'package:meshchat/ui/file_sharing.dart';
import 'package:meshchat/ui/presentation.dart';
import 'core_test.dart' show node;

Widget app(Widget home, {double scale = 1}) => MaterialApp(
  theme: ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: ink,
    colorScheme: const ColorScheme.dark(primary: mint, surface: panel),
  ),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: home,
);

Future<MeshService> testNode(WidgetTester tester) async {
  late MeshService service;
  await tester.runAsync(() async => service = await node());
  return service;
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      180,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Welcome and profile editor validate names and preview avatars', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = await testNode(tester);
    await tester.pumpWidget(
      app(
        ListenableBuilder(
          listenable: s,
          builder: (_, _) =>
              s.identitySet ? Home(service: s) : IdentitySetup(service: s),
        ),
      ),
    );
    expect(find.text('WELCOME TO MESHCHAT'), findsOneWidget);
    await tapVisible(tester, find.text('Continue to MeshChat'));
    await tester.pumpAndSettle();
    expect(
      find.text('Display name must contain 1–32 characters'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), '  Visitor  ');
    await tester.pump();
    expect(
      tester.widget<ProfileAvatar>(find.byType(ProfileAvatar)).name,
      '  Visitor  ',
    );
    await tester.pumpWidget(app(Home(service: s)));
    expect(find.text('Direct Messages'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text(s.identity.name));
    await tester.enterText(find.byType(TextFormField), '');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Enter a display name.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'New Visitor');
    await tester.pump();
    expect(
      tester.widget<ProfileAvatar>(find.byType(ProfileAvatar).last).name,
      'New Visitor',
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text(s.identity.name), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Sample messages, attachments and unread counts stay out of production state',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = await testNode(tester);
      await tester.pumpWidget(app(Home(service: s), scale: 1.3));
      expect(find.text('Direct Messages'), findsOneWidget);
      await tapVisible(tester, find.text('Person 1'));
      final screen = tester.widget<ConversationScreen>(
        find.byType(ConversationScreen),
      );
      expect(screen.demo.unread['demo-1'], isNull);
      expect(find.text('Online'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'A local review message');
      await tester.pump();
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      expect(find.text('A local review message'), findsOneWidget);
      expect(screen.demo.messages('demo-1').last.mine, isTrue);
      await tester.tap(find.byTooltip('Attach file'));
      await tester.pumpAndSettle();
      expect(find.text('To Person 1'), findsOneWidget);
      await tapVisible(tester, find.text('Select file'));
      await tester.tap(find.text('Quick attachment'));
      await tester.pumpAndSettle();
      expect(find.text('Notes.txt'), findsOneWidget);
      expect(find.textContaining('TXT ·'), findsOneWidget);
      await tapVisible(tester, find.text('Send file'));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        screen.demo.messages('demo-1').last.attachment!.state,
        DemoTransferState.completed,
      );
      expect(s.messages, isEmpty);
      expect(s.pending, isEmpty);
      expect(s.transfers, isEmpty);
      expect(s.peers, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Broadcast'));
      expect(find.text('Everyone nearby'), findsOneWidget);
      expect(find.byTooltip('Send message'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('File recipient selection and demo retry work on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = await testNode(tester);
    final demo = DemoStore();
    addTearDown(demo.dispose);
    await tester.pumpWidget(
      app(
        ListenableBuilder(
          listenable: demo,
          builder: (_, _) => Scaffold(
            body: SingleChildScrollView(
              child: DemoTransfersSection(store: demo),
            ),
          ),
        ),
      ),
    );
    // A failed fixture is recoverable, and clear produces a genuine empty state.
    demo.retry(demo.transfers.last);
    await tester.pump(const Duration(seconds: 5));
    expect(demo.transfers.last.state, DemoTransferState.completed);
    demo.clear();
    await tester.pump();
    expect(find.text('No files shared yet'), findsOneWidget);
    await tester.pumpWidget(app(Home(service: s), scale: 1.5));
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Share a file'));
    expect(find.text('Choose recipient'), findsOneWidget);
    await tapVisible(tester, find.text('Person 2'));
    expect(find.text('To Person 2'), findsOneWidget);
    await tapVisible(tester, find.text('Select file'));
    await tester.tap(find.text('Quick attachment'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Send file'));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(ShareFileScreen), findsNothing);
    expect(s.transfers, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('Profile setup survives restart', () async {
    final s = await node();
    await s.settings(name: 'Visitor');
    final restored = MeshService(
      Repository(s.repository.directory, s.repository.key),
    );
    await restored.init(nativeRadio: false);
    expect(restored.identitySet, isTrue);
    expect(restored.identity.name, 'Visitor');
    await restored.shutdown();
  });

  test(
    'UI contact labels hide addresses without changing stored names',
    () async {
      final s = await node();
      s.peers['test-peer'] = {
        'id': 'test-peer',
        'name': '192.168.1.5',
        'online': true,
      };
      expect(nearbyContacts(s).single.name, 'Nearby person');
      expect(s.peers['test-peer']!['name'], '192.168.1.5');
      expect(displayName('Person 1'), 'Person 1');
      expect(displayName('fe80::1'), 'Nearby person');
      expect(ProfileAvatar(name: '🧑🏽‍💻').name, '🧑🏽‍💻');
      final sample = UiFile.sample();
      expect((await sample.read()).length, sample.size);
      expect(fileType(sample.name), 'TXT');
      expect(await Directory(s.repository.directory.path).exists(), isTrue);
    },
  );
}
