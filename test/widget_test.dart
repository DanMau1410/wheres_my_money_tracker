import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wheres_my_money_tracker/main.dart';

// Every Supabase request goes to this fake server, so the tests need no network.
http.Response Function(http.BaseRequest) respond = (_) => jsonReply(200, []);

http.Response jsonReply(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Future<void> initSupabase() async {
  SharedPreferences.setMockInitialValues({});
  await Supabase.initialize(
    url: 'https://test.supabase.co',
    publishableKey: 'test-key',
    // postgrest reads response.request, so the fake reply must carry the request too.
    httpClient: MockClient.streaming((request, _) async {
      final reply = respond(request);
      return http.StreamedResponse(
        Stream.value(reply.bodyBytes),
        reply.statusCode,
        headers: reply.headers,
        request: request,
      );
    }),
  );
}

// The todos page only exists for a signed-in user, so tests start from a fake session.
Future<void> signInFake() async {
  final expiresAt =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000;
  await Supabase.instance.client.auth.recoverSession(
    jsonEncode({
      'access_token': 'fake.access.token',
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': expiresAt,
      'user': {
        'id': 'user-1',
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': 'a@b.test',
        'app_metadata': <String, Object>{},
        'user_metadata': <String, Object>{},
        'created_at': '2026-01-01T00:00:00Z',
      },
    }),
  );
}

// The fake client answers on real async work, which the test clock doesn't wait for.
Future<void> loadTodos(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump();
}

void main() {
  setUpAll(initSupabase);
  tearDown(
    () => Supabase.instance.client.auth.signOut(scope: SignOutScope.local),
  );

  testWidgets('signed-out app shows the sign-in form', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });

  testWidgets('a rejected sign-in shows the error message', (tester) async {
    respond = (_) => jsonReply(400, {
      'error': 'invalid_grant',
      'error_description': 'Invalid login credentials',
    });

    await tester.pumpWidget(const MaterialApp(home: SignInPage()));
    await tester.enterText(find.byType(TextField).first, 'a@b.test');
    await tester.enterText(find.byType(TextField).last, 'wrong');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid login credentials'), findsOneWidget);
  });

  testWidgets('todos page lists the rows it gets back', (tester) async {
    respond = (_) => jsonReply(200, [
      {'title': 'Buy milk'},
    ]);

    await signInFake();
    await tester.pumpWidget(const MaterialApp(home: TodosPage()));
    await loadTodos(tester);

    expect(find.text('Buy milk'), findsOneWidget);
  });

  testWidgets('todos page says so when there are none', (tester) async {
    respond = (_) => jsonReply(200, []);

    await signInFake();
    await tester.pumpWidget(const MaterialApp(home: TodosPage()));
    await loadTodos(tester);

    expect(find.text('No todos yet.'), findsOneWidget);
  });

  testWidgets('todos page shows the error when the request fails', (
    tester,
  ) async {
    respond = (_) => jsonReply(404, {'message': 'boom', 'code': 'X'});

    await signInFake();
    await tester.pumpWidget(const MaterialApp(home: TodosPage()));
    await loadTodos(tester);

    expect(find.textContaining('PostgrestException'), findsOneWidget);
  });

  testWidgets('sign-out button can be tapped', (tester) async {
    await signInFake();
    await tester.pumpWidget(const MaterialApp(home: TodosPage()));
    await loadTodos(tester);

    await tester.tap(find.byIcon(Icons.logout));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
