import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether the docked navigation sidebar is open. One choice for every screen
/// with the menu, kept between launches. Closed until the reader opens it.
class SidebarDock extends ChangeNotifier {
  SidebarDock._(this._prefs) : _open = _prefs?.getBool(key) ?? false;

  static const String key = 'desktop_sidebar_open';

  final SharedPreferences? _prefs;
  bool _open;

  static SidebarDock? _shared;

  static SidebarDock get shared => _shared ??= SidebarDock._(null);

  /// Call once at startup, before the first screen is built.
  static void load(SharedPreferences prefs) => _shared = SidebarDock._(prefs);

  @visibleForTesting
  static void debugReset() => _shared = null;

  bool get open => _open;

  void toggle() {
    _open = !_open;
    notifyListeners();
    final prefs = _prefs;
    if (prefs != null) unawaited(prefs.setBool(key, _open));
  }
}

/// Puts the navigation menu beside the page instead of over it.
///
/// On a desktop window with room for both, the menu is a docked sidebar: the
/// menu button shows and hides it, the page narrows to make room, nothing is
/// dimmed and a click on the page leaves it open. Anywhere else (phones,
/// tablets, a narrow window) [builder] gets the menu back to use as its
/// Scaffold's drawer, as always.
///
/// Inside a page that already has the sidebar (a chat open beside the Chats
/// list) nothing is docked twice: the inner screen's button moves the outer
/// sidebar.
class SidebarHost extends StatelessWidget {
  const SidebarHost({required this.sidebar, required this.builder, super.key});

  /// The menu; null on a screen without one.
  final Widget? sidebar;

  /// Builds the page. `drawer` is null while the menu is docked.
  final Widget Function(BuildContext context, Widget? drawer) builder;

  /// Material's own drawer width.
  static const double width = 304;

  /// Narrowest the page gets beside the sidebar: never a phone's layout.
  static const double minPageWidth = 600;

  /// Whether this is the desktop app.
  static bool get isDesktop =>
      !kIsWeb &&
      switch (defaultTargetPlatform) {
        TargetPlatform.linux ||
        TargetPlatform.macOS ||
        TargetPlatform.windows => true,
        _ => false,
      };

  @override
  Widget build(BuildContext context) {
    if (!isDesktop) return builder(context, sidebar);
    if (SidebarScope.maybeOf(context) != null) return builder(context, null);
    final menu = sidebar;
    if (menu == null) return builder(context, null);

    final dock = SidebarDock.shared;
    final route = ModalRoute.of(context);
    return ListenableBuilder(
      listenable: dock,
      builder: (context, _) {
        final size = MediaQuery.sizeOf(context);
        final fits = size.width >= width + minPageWidth;
        final open = fits && dock.open;
        Widget page = Builder(
          builder: (context) => builder(context, fits ? null : menu),
        );
        if (fits) {
          page = SidebarScope(open: open, route: route, child: page);
        }
        // The same row whatever shows, and a keyed page in it: opening the
        // sidebar or resizing the window keeps the page's scroll position.
        return ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (open)
                SizedBox(
                  key: const ValueKey('docked-sidebar'),
                  width: width,
                  child: DockedSidebar(child: menu),
                ),
              Expanded(
                key: const ValueKey('docked-sidebar-page'),
                child: MediaQuery(
                  // What the page sees as the screen is the room it has.
                  data: MediaQuery.of(context).copyWith(
                    size: open ? Size(size.width - width, size.height) : size,
                  ),
                  child: page,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Over a page whose menu is the docked sidebar, open or not.
class SidebarScope extends InheritedWidget {
  const SidebarScope({
    required this.open,
    required this.route,
    required super.child,
    super.key,
  });

  final bool open;

  /// The route of the screen that has the sidebar. A screen pushed in one of
  /// its panes is on another one, and keeps its own back button.
  final ModalRoute<Object?>? route;

  static SidebarScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SidebarScope>();

  /// Whether the screen of [context] has the sidebar as its own menu.
  static bool isMenuOf(BuildContext context) {
    final scope = maybeOf(context);
    return scope != null && identical(scope.route, ModalRoute.of(context));
  }

  /// Width the open sidebar takes from the window [context] is in.
  static double widthOf(BuildContext context) =>
      (maybeOf(context)?.open ?? false) ? SidebarHost.width : 0;

  /// What a menu button does: shows or hides the docked sidebar, or opens the
  /// Scaffold's drawer where there is none.
  static void toggleMenu(BuildContext context) {
    if (context.getInheritedWidgetOfExactType<SidebarScope>() != null) {
      SidebarDock.shared.toggle();
    } else {
      Scaffold.of(context).openDrawer();
    }
  }

  @override
  bool updateShouldNotify(SidebarScope oldWidget) =>
      open != oldWidget.open || !identical(route, oldWidget.route);
}

/// Marks what is inside the docked sidebar: there is no drawer route to close
/// there, and popping one would close the page itself.
class DockedSidebar extends InheritedWidget {
  const DockedSidebar({required super.child, super.key});

  static bool contains(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DockedSidebar>() != null;

  @override
  bool updateShouldNotify(DockedSidebar oldWidget) => false;
}
