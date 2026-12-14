// openChatWithParent on desktop: the library below the chat is built once the
// chat covers it, not in the same frames as the chat's transition, and going
// back early still finds it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hermes_android/core/navigation/chat_route.dart';
import 'package:hermes_android/core/theme/app_theme.dart';

void main() {
  Future<NavigatorState> open(WidgetTester tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        theme: AppTheme.fromId('dark'),
        home: const Scaffold(body: Text('home')),
      ),
    );
    openChatWithParent<void>(
      tester.element(find.text('home')),
      parentBuilder: (_) => const Scaffold(body: Text('library')),
      builder: (_) => const Scaffold(body: Text('chat')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return key.currentState!;
  }

  final library = find.text('library', skipOffstage: false);

  testWidgets('built when covered', (tester) async {
    final navigator = await open(tester);
    expect(find.text('chat'), findsOneWidget);
    expect(find.text('home'), findsOneWidget, reason: 'still under the fade');
    expect(library, findsNothing);
    await tester.pumpAndSettle();
    expect(library, findsOneWidget);
    expect(find.text('library'), findsNothing);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('library'), findsOneWidget);
    expect(find.text('chat'), findsNothing);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('back before the chat has faded in', (tester) async {
    final navigator = await open(tester);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('library'), findsOneWidget);
    expect(find.text('chat'), findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('phones build both at once, as before', (tester) async {
    await open(tester);
    expect(library, findsOneWidget);
  });
}
