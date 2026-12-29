import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshchat/core/mesh_service.dart';
import 'package:meshchat/main.dart';
import 'package:meshchat/ui/presentation.dart';
import 'core_test.dart' show node;

Widget screen(
  Widget child, {
  Object screenKey = 'entry',
  bool reduceMotion = false,
}) => MaterialApp(
  theme: meshLightTheme,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: child!,
  ),
  home: ScreenTransition(transitionKey: screenKey, child: child),
);

Finder destination(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

Future<MeshService> testNode(WidgetTester tester) async {
  late MeshService service;
  await tester.runAsync(() async => service = await node());
  return service;
}

void main() {
  testWidgets('App entry animates while profile and navigation remain usable', (
    tester,
  ) async {
    final service = await testNode(tester);
    await tester.pumpWidget(screen(IdentitySetup(service: service)));
    final welcome = find.text('WELCOME TO MESHCHAT');
    final initialY = tester.getTopLeft(welcome).dy;
    await tester.pump(const Duration(milliseconds: 100));
    final middleY = tester.getTopLeft(welcome).dy;
    await tester.enterText(find.byType(TextField), 'Visitor');
    expect(find.text('Visitor'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 200));
    expect(initialY, greaterThan(middleY));
    expect(middleY, greaterThan(tester.getTopLeft(welcome).dy));

    await tester.pumpWidget(screen(Home(service: service), screenKey: 'inbox'));
    final inbox = find.text('Your first hello starts here');
    final inboxInitialY = tester.getTopLeft(inbox).dy;
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getTopLeft(inbox).dy, lessThan(inboxInitialY));
    await tester.tap(destination('Nearby'));
    await tester.pump();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(find.text('People nearby'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Rapid tab changes use the latest tab without replay on updates',
    (tester) async {
      final service = await testNode(tester);
      await tester.pumpWidget(MaterialApp(home: Home(service: service)));
      await tester.tap(destination('Nearby'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final nearby = find.text('People nearby');
      final middleY = tester.getTopLeft(nearby).dy;
      await tester.runAsync(() => service.settings(name: 'Updated name'));
      await tester.pump();
      expect(tester.getTopLeft(nearby).dy, middleY);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getTopLeft(nearby).dy, lessThan(middleY));

      for (final label in ['Connect', 'Files', 'Chat', 'Settings']) {
        await tester.tap(destination(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        4,
      );
      expect(find.text('YOUR DEVICE, YOUR RULES'), findsOneWidget);
      expect(find.text('Connect nearby'), findsNothing);
      await tester.pumpAndSettle();
      final heading = find.text('YOUR DEVICE, YOUR RULES');
      final settledY = tester.getTopLeft(heading).dy;
      await tester.tap(destination('Settings'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getTopLeft(heading).dy, settledY);
      await tester.pumpAndSettle();

      await tester.tap(destination('Chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Broadcast'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.text('Broadcast channel'), findsOneWidget);
      await tester.tap(find.text('Direct Messages'));
      await tester.pump();
      expect(find.text('Your first hello starts here'), findsOneWidget);
      expect(find.text('Broadcast channel'), findsNothing);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduced motion skips entry and tab movement immediately', (
    tester,
  ) async {
    final service = await testNode(tester);
    await tester.pumpWidget(screen(Home(service: service), reduceMotion: true));
    final inbox = find.text('Your first hello starts here');
    final initialY = tester.getTopLeft(inbox).dy;
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getTopLeft(inbox).dy, initialY);
    await tester.tap(destination('Nearby'));
    await tester.pump();
    final nearby = find.text('People nearby');
    final nearbyY = tester.getTopLeft(nearby).dy;
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getTopLeft(nearby).dy, nearbyY);
    await tester.tap(find.byTooltip('Connection controls'));
    await tester.pump();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );
    expect(find.text('Connect nearby'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Enabling reduced motion finishes an in-flight entrance', (
    tester,
  ) async {
    final service = await testNode(tester);
    await tester.pumpWidget(screen(IdentitySetup(service: service)));
    await tester.pump(const Duration(milliseconds: 100));
    final welcome = find.text('WELCOME TO MESHCHAT');
    final movingY = tester.getTopLeft(welcome).dy;
    await tester.enterText(find.byType(TextField), 'Visitor');
    await tester.pumpWidget(
      screen(IdentitySetup(service: service), reduceMotion: true),
    );
    final settledY = tester.getTopLeft(welcome).dy;
    expect(settledY, lessThan(movingY));
    expect(find.text('Visitor'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getTopLeft(welcome).dy, settledY);
    await tester.pumpWidget(const SizedBox());
  });
}
