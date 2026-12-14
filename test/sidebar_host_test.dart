// The docked sidebar of desktop windows: the menu button shows and hides it
// beside the page, with no veil, and a click on the page leaves it open.
// Phones and narrow windows keep the drawer over the page.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hermes_android/core/screens/gateway_manager_screen.dart';
import 'package:hermes_android/core/services/connection_manager.dart';
import 'package:hermes_android/core/theme/app_theme.dart';
import 'package:hermes_android/core/widgets/hermes_app_bar.dart';
import 'package:hermes_android/core/widgets/hermes_drawer.dart';
import 'package:hermes_android/core/widgets/sidebar_host.dart';
import 'package:hermes_android/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _sidebar = ValueKey('docked-sidebar');
const _page = ValueKey('page-body');
final _linux = TargetPlatformVariant.only(TargetPlatform.linux);

void _window(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// A section built like the four real ones, on a route above a first one.
class _Section extends StatelessWidget {
  const _Section(this.manager, {this.inner});

  final ConnectionManager manager;
  final Widget? inner;

  @override
  Widget build(BuildContext context) => SidebarHost(
    sidebar: HermesDrawer(
      connection: null,
      connManager: manager,
      current: DrawerSection.sessions,
    ),
    builder: (context, drawer) => Scaffold(
      drawer: drawer,
      appBar: const HermesAppBar(title: Text('section')),
      body:
          inner ??
          ListView.builder(
            key: _page,
            itemExtent: 50,
            itemBuilder: (_, i) => Text('row $i'),
          ),
    ),
  );
}

Future<ConnectionManager> _pump(
  WidgetTester tester, {
  Widget Function(ConnectionManager manager)? home,
}) async {
  final prefs = await SharedPreferences.getInstance();
  SidebarDock.load(prefs);
  final manager = await ConnectionManager.create(prefs);
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      locale: const Locale('en'),
      theme: AppTheme.fromId('dark'),
      localizationsDelegates: Strings.localizationsDelegates,
      supportedLocales: Strings.supportedLocales,
      home: const Text('first route'),
    ),
  );
  navigator.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => home?.call(manager) ?? _Section(manager),
    ),
  );
  await tester.pumpAndSettle();
  return manager;
}

Future<void> _tapMenu(WidgetTester tester) async {
  await tester.tap(find.byType(DrawerButton).first);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(SidebarDock.debugReset);

  testWidgets('the button toggles it beside the page, with no veil, and a '
      'click on the page leaves it open', (tester) async {
    _window(tester, 1920);
    await _pump(tester);
    expect(find.byKey(_sidebar), findsNothing);
    expect(tester.getRect(find.byKey(_page)).left, 0);

    final barriers = find.byType(ModalBarrier).evaluate().length;
    await _tapMenu(tester);
    expect(tester.getRect(find.byKey(_sidebar)).width, SidebarHost.width);
    final page = tester.getRect(find.byKey(_page));
    expect(page.left, SidebarHost.width);
    expect(page.right, 1920);
    expect(find.byType(ModalBarrier).evaluate().length, barriers);
    expect(
      tester.state<ScaffoldState>(find.byType(Scaffold)).isDrawerOpen,
      isFalse,
    );

    await tester.tapAt(const Offset(1200, 500));
    await tester.pumpAndSettle();
    expect(find.byKey(_sidebar), findsOneWidget);

    await _tapMenu(tester);
    expect(find.byKey(_sidebar), findsNothing);
    expect(tester.getRect(find.byKey(_page)).left, 0);
  }, variant: _linux);

  testWidgets('the page keeps its scroll, and sees the room it has', (
    tester,
  ) async {
    _window(tester, 1920);
    await _pump(tester);
    await tester.drag(find.byKey(_page), const Offset(0, -1000));
    await tester.pumpAndSettle();
    ScrollPosition position() => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(_page),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    final offset = position().pixels;
    expect(offset, greaterThan(0));

    await _tapMenu(tester);
    expect(position().pixels, offset);
    expect(
      MediaQuery.sizeOf(tester.element(find.byKey(_page))).width,
      1920 - SidebarHost.width,
    );
  }, variant: _linux);

  testWidgets('the choice is kept between launches', (tester) async {
    _window(tester, 1920);
    await _pump(tester);
    await _tapMenu(tester);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(SidebarDock.key), isTrue);
    SidebarDock.load(prefs);
    expect(SidebarDock.shared.open, isTrue);
  }, variant: _linux);

  testWidgets('its rows navigate without closing the page they are on', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({SidebarDock.key: true});
    _window(tester, 1920);
    await _pump(tester);
    final strings = Strings.of(tester.element(find.byKey(_page)));

    // The section already on screen: nothing happens.
    await tester.tap(find.text(strings.drawerSessions));
    await tester.pumpAndSettle();
    expect(find.byKey(_page), findsOneWidget);
    expect(find.byKey(_sidebar), findsOneWidget);

    // Another one opens over the first route.
    await tester.tap(find.text(strings.drawerInstances));
    await tester.pumpAndSettle();
    expect(find.byType(GatewayManagerScreen), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    expect(find.text('first route'), findsOneWidget);
  }, variant: _linux);

  testWidgets('a screen inside another docks nothing of its own, and one '
      'pushed in a pane keeps its back button', (tester) async {
    _window(tester, 1920);
    final pane = GlobalKey<NavigatorState>();
    await _pump(
      tester,
      home: (manager) => _Section(
        manager,
        inner: Navigator(
          key: pane,
          onGenerateRoute: (_) =>
              MaterialPageRoute<void>(builder: (_) => _Section(manager)),
        ),
      ),
    );
    await _tapMenu(tester);
    expect(find.byKey(_sidebar), findsOneWidget);

    pane.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(
          appBar: HermesAppBar(title: Text('pushed')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BackButton), findsOneWidget);
  }, variant: _linux);

  testWidgets('a narrow desktop window keeps the drawer over the page', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({SidebarDock.key: true});
    _window(tester, 800);
    await _pump(tester);
    expect(find.byKey(_sidebar), findsNothing);
    await _tapMenu(tester);
    expect(
      tester.state<ScaffoldState>(find.byType(Scaffold)).isDrawerOpen,
      isTrue,
    );
  }, variant: _linux);

  testWidgets('Android keeps the drawer over the page at any width', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({SidebarDock.key: true});
    _window(tester, 1920);
    await _pump(tester);
    expect(find.byKey(_sidebar), findsNothing);
    await _tapMenu(tester);
    expect(
      tester.state<ScaffoldState>(find.byType(Scaffold)).isDrawerOpen,
      isTrue,
    );
  });
}
