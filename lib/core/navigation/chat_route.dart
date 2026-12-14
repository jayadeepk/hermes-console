import 'package:flutter/material.dart';

import '../services/screen_read_timing.dart';
import '../widgets/sidebar_host.dart';
import 'unsaved_work_guard.dart';

/// Opens a chat as the only route above the app home.
///
/// Chats are destinations, not drill-down pages. Keeping section screens or
/// previous chats below them makes Android Back walk through stale
/// conversations. This helper preserves the first route (Home), removes every
/// intermediate route, and then opens the requested chat.
Future<T?> openChatFromHome<T extends Object?>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => openChatFromHomeNavigator<T>(Navigator.of(context), builder: builder);

/// Opens a contextual chat while preserving its owning section below it.
///
/// Bot Chat and Rooms belong to Mission Control: Android Back must return to
/// that surface, not flatten the route to Home like a generic conversation.
Future<T?> openChatFromSection<T extends Object?>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: builder));

/// Opens a chat above its canonical library, discarding stale sections/chats.
///
/// The resulting stack is always Home -> parent -> current chat. This keeps
/// Android Back predictable without resurrecting an earlier conversation.
Future<T?> openChatWithParent<T extends Object?>(
  BuildContext context, {
  required WidgetBuilder parentBuilder,
  required WidgetBuilder builder,
}) {
  // Root navigator: called from a drawer inside a tablet detail pane, the
  // nearest navigator would nest the list screen inside the pane.
  final navigator = Navigator.of(context, rootNavigator: true);
  return UnsavedWorkGuard.leaveWith<T>(navigator, () {
    // `[lecturas]`: a chat's reads are not those of the list below it.
    ScreenReadTiming.opened('chat');
    navigator.pushAndRemoveUntil<void>(
      SidebarHost.isDesktop
          ? _ParentRoute(builder: parentBuilder)
          : MaterialPageRoute<void>(builder: parentBuilder),
      (route) => route.isFirst,
    );
    return navigator.push<T>(MaterialPageRoute<T>(builder: builder));
  });
}

/// [NavigatorState] variant for app-level entry points such as notifications,
/// widgets, shares and voice hand-offs.
Future<T?> openChatFromHomeNavigator<T extends Object?>(
  NavigatorState navigator, {
  required WidgetBuilder builder,
}) {
  return UnsavedWorkGuard.leaveWith<T>(navigator, () {
    // `[lecturas]`: a chat's reads are not those of the screen before it.
    ScreenReadTiming.opened('chat');
    return navigator.pushAndRemoveUntil<T>(
      MaterialPageRoute<T>(builder: builder),
      (route) => route.isFirst,
    );
  });
}

/// The library below a chat opened with [openChatWithParent], on desktop.
///
/// Both screens used to be built in the same frame, and the chat's transition
/// stuttered. This one shows nothing (the old page stays visible under the
/// chat fading in) and builds its screen once the chat covers it, or at once
/// if the reader goes back before that.
class _ParentRoute extends MaterialPageRoute<void> {
  _ParentRoute({required super.builder});

  final ValueNotifier<bool> _built = ValueNotifier(false);

  void _buildWhenCovered(AnimationStatus status) {
    if (status == AnimationStatus.forward) return;
    secondaryAnimation?.removeStatusListener(_buildWhenCovered);
    // Statuses change while a frame is being built or animated.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isActive) _built.value = true;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void install() {
    super.install();
    secondaryAnimation?.addStatusListener(_buildWhenCovered);
  }

  @override
  void dispose() {
    secondaryAnimation?.removeStatusListener(_buildWhenCovered);
    _built.dispose();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => ValueListenableBuilder<bool>(
    valueListenable: _built,
    builder: (context, built, _) => built
        ? super.buildPage(context, animation, secondaryAnimation)
        : const SizedBox.shrink(),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => ValueListenableBuilder<bool>(
    valueListenable: _built,
    builder: (context, built, _) => built
        ? super.buildTransitions(context, animation, secondaryAnimation, child)
        : child,
  );
}
