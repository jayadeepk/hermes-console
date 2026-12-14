// The docked sidebar on the real Home, chat and Chats screens at a desktop
// window's size. With `SIDEBAR_SHOTS=<dir>` it also leaves the PNGs there.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hermes_android/core/screens/chat_screen.dart';
import 'package:hermes_android/core/screens/home_dashboard_screen.dart';
import 'package:hermes_android/core/screens/session_list_screen.dart';
import 'package:hermes_android/core/widgets/hermes_drawer.dart';
import 'package:hermes_android/core/widgets/sidebar_host.dart';

import 'support/a11y_main_screen_harness.dart'
    show clearA11yPlatformMocks, installA11yPlatformMocks, pumpA11yChat;
import 'support/design_shots.dart' show loadDesignFonts;

const _sidebar = ValueKey('docked-sidebar');
const _chatMenu = ValueKey('chat-menu-button');
final _linux = TargetPlatformVariant.only(TargetPlatform.linux);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull, reason: name);
  final dir = Platform.environment['SIDEBAR_SHOTS'] ?? '';
  if (dir.isEmpty) return;
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(const Rect.fromLTWH(0, 0, 1920, 1080));
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('$dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  tearDown(SidebarDock.debugReset);

  testWidgets('chat, Home and Chats share the docked sidebar', (tester) async {
    await loadDesignFonts();
    for (final family in const ['HermesSymbols', 'HermesSymbolsFilled']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
    }
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    installA11yPlatformMocks();
    addTearDown(clearA11yPlatformMocks);
    // Asked for on Linux only: the folder of imported companions.
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final support = Directory.systemTemp.createTempSync('sidebar-test-');
    addTearDown(() => support.deleteSync(recursive: true));
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(paths, (_) async => support.path);
    addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
    await pumpA11yChat(tester, textScale: 1);
    await _settle(tester);
    expect(find.byKey(_sidebar), findsNothing);
    await _shot(tester, '1-chat-closed');

    // Chat: the button docks it, a click on the chat leaves it, the button
    // takes it away, and the chat stays on screen throughout.
    await tester.tap(find.byKey(_chatMenu));
    await _settle(tester);
    expect(find.byKey(_sidebar), findsOneWidget);
    expect(
      tester.getRect(find.byKey(_chatMenu)).left,
      greaterThanOrEqualTo(SidebarHost.width),
    );
    await _shot(tester, '2-chat-open');
    await tester.tapAt(const Offset(1100, 500));
    await _settle(tester);
    expect(find.byKey(_sidebar), findsOneWidget);
    await tester.tap(find.byKey(_chatMenu));
    await _settle(tester);
    expect(find.byKey(_sidebar), findsNothing);
    expect(find.byType(ChatScreen), findsOneWidget);

    // Chats, from the sidebar's own row: still open there.
    await tester.tap(find.byKey(_chatMenu));
    await _settle(tester);
    HermesDrawer menu() => tester.widget<HermesDrawer>(
      find.descendant(
        of: find.byKey(_sidebar),
        matching: find.byType(HermesDrawer),
      ),
    );
    Finder row(String label) =>
        find.descendant(of: find.byKey(_sidebar), matching: find.text(label));
    expect(menu().current, DrawerSection.chat);
    await tester.tap(row('Conversations'));
    await tester.pump();
    // Midway, the sidebar's rows have not moved: only the page changes.
    await tester.pump(const Duration(milliseconds: 150));
    final voices = row('Voice');
    expect(voices, findsNWidgets(2));
    expect(find.byType(ChatScreen), findsOneWidget, reason: 'not Home');
    expect(find.byType(HomeDashboardScreen), findsNothing);
    expect(tester.getRect(voices.first), tester.getRect(voices.last));
    await _shot(tester, '3-chats-midway');
    await _settle(tester);
    expect(find.byType(ChatScreen), findsNothing);
    expect(find.byType(SessionListScreen), findsOneWidget);
    expect(menu().current, DrawerSection.sessions);
    await _shot(tester, '3-chats-open');
    await tester.tap(find.byTooltip('Menu').hitTestable().first);
    await _settle(tester);
    expect(find.byKey(_sidebar), findsNothing);
    await _shot(tester, '4-chats-closed');
    await tester.tap(find.byTooltip('Menu').hitTestable().first);
    await _settle(tester);

    // New chat: only the chat is built while it fades in; the list below it,
    // once covered. Back returns to that list.
    await tester.tap(row('New chat'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(ChatScreen), findsOneWidget);
    await _shot(tester, '4-new-chat-midway');
    await _settle(tester);
    expect(find.byType(SessionListScreen), findsNothing);
    expect(find.byType(SessionListScreen, skipOffstage: false), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await _settle(tester);
    expect(find.byType(ChatScreen), findsNothing);
    expect(find.byType(SessionListScreen), findsOneWidget);

    // Home, and its own button.
    await tester.tap(row('Home'));
    await _settle(tester);
    expect(find.byType(SessionListScreen), findsNothing);
    expect(find.byType(HomeDashboardScreen), findsOneWidget);
    expect(menu().current, DrawerSection.home);
    await _shot(tester, '5-home-open');
    await tester.tap(find.byType(DrawerButton));
    await _settle(tester);
    expect(find.byKey(_sidebar), findsNothing);
    expect(find.byType(HomeDashboardScreen), findsOneWidget);

    // The engine's «fonts changed» message for the fonts loaded above comes in
    // real time: let it in while there is still a tree to lay out.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }, variant: _linux);
}
