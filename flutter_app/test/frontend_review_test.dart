import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshchat/core/mesh_service.dart';
import 'package:meshchat/core/repository.dart';
import 'package:meshchat/main.dart';
import 'package:meshchat/ui/direct_messages.dart';
import 'package:meshchat/ui/file_sharing.dart';
import 'package:meshchat/ui/presentation.dart';
import 'core_test.dart' show node, pair, eventually;

Widget app(Widget home, {double scale = 1}) => MaterialApp(
  theme: meshLightTheme,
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

Future<void> tapVisible(
  WidgetTester tester,
  Finder finder, {
  double delta = 180,
}) async {
  await reveal(tester, finder, delta: delta);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> reveal(
  WidgetTester tester,
  Finder finder, {
  double delta = 180,
}) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      delta,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

class TestFilePicker extends FilePicker {
  FilePickerResult? next;
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => next;
}

void phone(WidgetTester tester, {double width = 360, double height = 800}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUp(() => FilePicker.platform = TestFilePicker());
  testWidgets(
    'Welcome uses a user icon, validates names and creates a real profile',
    (tester) async {
      phone(tester, width: 320, height: 740);
      final s = await testNode(tester);
      var profileSaved = false;
      await tester.pumpWidget(
        app(
          ListenableBuilder(
            listenable: s,
            builder: (_, _) => s.identitySet
                ? Home(service: s)
                : IdentitySetup(
                    service: s,
                    onComplete: () => profileSaved = true,
                  ),
          ),
          scale: 1.3,
        ),
      );
      expect(find.text('WELCOME TO MESHCHAT'), findsOneWidget);
      expect(find.text('?'), findsNothing);
      expect(find.byIcon(Icons.person_outline_rounded), findsWidgets);
      await tapVisible(tester, find.text('Continue to MeshChat'));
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
      await tester.runAsync(() async {
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await eventually(() => profileSaved);
      });
      await tester.pumpAndSettle();
      expect(s.identity.name, 'Visitor');
      expect(find.text('Your first hello starts here'), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Visitor'));
      await tester.enterText(find.byType(TextFormField), '');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('Enter a display name.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Fresh Chat, Nearby and Files have no fabricated people or transfers',
    (tester) async {
      phone(tester, width: 320, height: 740);
      final s = await testNode(tester);
      await tester.pumpWidget(app(Home(service: s), scale: 1.5));
      await tester.pumpAndSettle();
      expect(find.text('Your first hello starts here'), findsOneWidget);
      expect(find.textContaining(RegExp(r'Person [1-5]')), findsNothing);
      await tapVisible(tester, find.text('Start a conversation'));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      await tester.tap(find.text('Nearby'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Your network starts here'));
      expect(find.text('Your network starts here'), findsOneWidget);
      expect(find.textContaining(RegExp(r'Person [1-5]')), findsNothing);
      await tester.tap(find.text('Files'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('No files shared yet'));
      expect(find.text('No files shared yet'), findsOneWidget);
      expect(find.text('Notes.txt'), findsNothing);
      expect(find.text('Recent transfers'), findsNothing);
      await tapVisible(tester, find.text('Share a file'), delta: -180);
      expect(find.text('No one connected yet'), findsOneWidget);
      await tapVisible(tester, find.text('Find people nearby'));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      expect(find.byType(ShareFileScreen), findsNothing);
      expect(s.messages, isEmpty);
      expect(s.transfers, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Inbox contains only actual conversations, newest first and offline retained',
    (tester) async {
      final s = await testNode(tester);
      s.peers.addAll({
        'new-peer': {'id': 'new-peer', 'name': 'New neighbour', 'online': true},
        'past-peer': {'id': 'past-peer', 'name': 'Riya', 'online': false},
      });
      s.messages.addAll([
        {
          'id': 'old',
          'from': s.identity.id,
          'to': 'past-peer',
          'body': 'See you soon',
          'time': 1000,
          'status': 'Queued',
        },
        {
          'id': 'new',
          'from': 'absent-peer',
          'to': s.identity.id,
          'name': 'Alex',
          'body': 'Hello again',
          'time': 2000,
          'status': 'Received',
        },
        {
          'id': 'public',
          'from': 'new-peer',
          'to': '#LongFast',
          'name': 'New neighbour',
          'body': 'Public hello',
          'time': 3000,
          'status': 'Received',
        },
      ]);
      expect(conversationContacts(s).map((c) => c.name), ['Alex', 'Riya']);
      await tester.pumpWidget(app(Home(service: s)));
      expect(find.text('Alex'), findsOneWidget);
      expect(find.text('Riya'), findsOneWidget);
      expect(find.text('New neighbour'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Alex')).dy,
        lessThan(tester.getTopLeft(find.text('Riya')).dy),
      );
      await tester.tap(find.text('Riya'));
      await tester.pumpAndSettle();
      expect(find.text('See you soon'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Broadcast attachment opens a useful empty state instead of a disabled button',
    (tester) async {
      phone(tester, width: 320, height: 740);
      final s = await testNode(tester);
      await tester.pumpWidget(app(Home(service: s), scale: 1.3));
      await tester.tap(find.text('Broadcast'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Share a file'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Files are shared directly, not broadcast.'),
        findsOneWidget,
      );
      expect(find.text('No one connected yet'), findsOneWidget);
      await tapVisible(tester, find.text('Find people nearby'));
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Broadcast attachment selects a device file and creates a real recipient offer',
    (tester) async {
      phone(tester, width: 320, height: 740);
      final sender = await testNode(tester);
      final receiver = await testNode(tester);
      late File file;
      await tester.runAsync(() async {
        await receiver.settings(name: 'Riya');
        await pair(sender, receiver);
        file = await File(
          '${sender.repository.directory.path}/report.txt',
        ).writeAsString('A real attachment');
      });
      final previousPicker = FilePicker.platform;
      final picker = TestFilePicker()
        ..next = FilePickerResult([
          PlatformFile(name: 'report.txt', size: 17, path: file.path),
        ]);
      FilePicker.platform = picker;
      addTearDown(() => FilePicker.platform = previousPicker);
      await tester.pumpWidget(app(Home(service: sender), scale: 1.5));
      expect(
        find.text('Riya'),
        findsNothing,
      ); // discovery alone is not a conversation
      await tester.tap(find.text('Broadcast'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Share a file'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Riya'));
      await tapVisible(tester, find.text('Select file'));
      expect(find.text('report.txt'), findsOneWidget);
      picker.next = null;
      await tapVisible(tester, find.text('Change file'));
      expect(
        find.text('report.txt'),
        findsOneWidget,
      ); // cancelling keeps the selection
      await tester.ensureVisible(find.text('Send file'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Send file'));
        await eventually(() => receiver.transfers.isNotEmpty);
      });
      await tester.pumpAndSettle();
      expect(receiver.transfers.values.single['name'], 'report.txt');
      expect(
        receiver.transfers.values.single['status'],
        'Awaiting your approval',
      );
      expect(sender.transfers.values.single['peer'], receiver.identity.id);
      expect(find.byType(ShareFileScreen), findsNothing);
      await tester.tap(find.text('Chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Direct Messages'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Riya'));
      expect(
        find.text('Riya'),
        findsOneWidget,
      ); // file-only conversations are retained
      expect(find.text('report.txt'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('Profile and real conversation history survive restart', () async {
    final s = await node();
    await s.settings(name: 'Visitor');
    s.messages.add({
      'id': 'saved',
      'from': 'past-peer',
      'to': s.identity.id,
      'name': 'Alex',
      'body': 'Hello',
      'time': 1000,
      'status': 'Received',
    });
    await s.persist();
    final restored = MeshService(
      Repository(s.repository.directory, s.repository.key),
    );
    await restored.init(nativeRadio: false);
    expect(restored.identitySet, isTrue);
    expect(restored.identity.name, 'Visitor');
    expect(conversationContacts(restored).single.name, 'Alex');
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
      expect(conversationContacts(s), isEmpty);
      expect(s.peers['test-peer']!['name'], '192.168.1.5');
      expect(displayName('Alex'), 'Alex');
      expect(displayName('fe80::1'), 'Nearby person');
      expect(fileType('report.txt'), 'TXT');
    },
  );
}
