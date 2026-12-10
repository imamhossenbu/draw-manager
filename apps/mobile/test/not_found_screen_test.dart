import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/widgets/not_found_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

// No EasyLocalization here: tr() returns the key.
void main() {
  testWidgets('unknown route shows the not-found page; its button goes home', (t) async {
    final router = GoRouter(
      initialLocation: '/nowhere',
      errorBuilder: (_, _) => const NotFoundScreen(),
      routes: [GoRoute(path: '/home', builder: (_, _) => const Scaffold(body: Text('HOME')))],
    );
    await t.pumpWidget(MaterialApp.router(theme: buildTheme(), routerConfig: router));
    await t.pumpAndSettle();
    expect(find.text('notFound.title'), findsOneWidget);
    await t.tap(find.text('notFound.home'));
    await t.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });
}
