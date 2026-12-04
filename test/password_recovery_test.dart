import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itone/main.dart';
import 'package:itone/services/password_recovery_marker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuth extends GoTrueClient {
  _FakeAuth() : super(autoRefreshToken: false);

  final events = StreamController<AuthState>.broadcast(sync: true);
  Session? session;
  String? updatedPassword;
  int refreshes = 0;

  @override
  Stream<AuthState> get onAuthStateChange => events.stream;

  @override
  Session? get currentSession => session;

  @override
  User? get currentUser => session?.user;

  void emit(AuthChangeEvent event, Session? value) {
    session = value;
    events.add(AuthState(event, value));
  }

  @override
  Future<UserResponse> updateUser(
    UserAttributes attributes, {
    String? emailRedirectTo,
  }) async {
    updatedPassword = attributes.password;
    events.add(AuthState(AuthChangeEvent.userUpdated, session));
    return UserResponse.fromJson({
      'id': 'user',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': '2026-01-01T00:00:00Z',
    });
  }

  @override
  Future<AuthResponse> refreshSession([String? refreshToken]) async {
    refreshes++;
    events.add(AuthState(AuthChangeEvent.tokenRefreshed, session));
    return AuthResponse(session: session);
  }
}

void main() {
  final session = Session(
    accessToken: 'test-token',
    tokenType: 'bearer',
    user: const User(
      id: 'user',
      appMetadata: {},
      userMetadata: {},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    ),
  );

  test('startup callback requires the recovered session token', () {
    final callback = Uri.parse(
      'https://example.test/#access_token=test-token&type=recovery',
    );
    expect(isRecoveryCallbackForSession(callback, session), isTrue);
    expect(isRecoveryCallbackForSession(callback, null), isFalse);
    expect(
      isRecoveryCallbackForSession(
        Uri.parse('https://example.test/#access_token=other&type=recovery'),
        session,
      ),
      isFalse,
    );
  });

  testWidgets('recovery survives a reload and is cleared on sign-out', (
    tester,
  ) async {
    final auth = _FakeAuth()..session = session;
    final marker = PasswordRecoveryMarker();
    addTearDown(auth.events.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          auth: auth,
          initialRecovery: true,
          recoveryMarker: marker,
        ),
      ),
    );
    expect(find.text('Restablece tu contraseña'), findsOneWidget);
    expect(marker.userId, session.user.id);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(auth: auth, recoveryMarker: marker),
      ),
    );
    expect(find.text('Restablece tu contraseña'), findsOneWidget);
    auth.emit(AuthChangeEvent.signedOut, null);
    await tester.pump();
    expect(marker.userId, isNull);
  });

  testWidgets('recovery event opens password form until sign-out', (
    tester,
  ) async {
    final auth = _FakeAuth();
    addTearDown(auth.events.close);
    await tester.pumpWidget(MaterialApp(home: AuthGate(auth: auth)));
    auth.emit(AuthChangeEvent.passwordRecovery, session);
    await tester.pump();
    expect(find.text('Restablece tu contraseña'), findsOneWidget);
    auth.emit(AuthChangeEvent.userUpdated, session);
    await tester.pump();
    expect(find.text('Restablece tu contraseña'), findsOneWidget);
    auth.emit(AuthChangeEvent.signedOut, null);
    await tester.pump();
    expect(find.text('Restablece tu contraseña'), findsNothing);
    expect(find.text('Crea tu empresa'), findsOneWidget);
  });

  testWidgets('recovery form validates and updates the password', (
    tester,
  ) async {
    final auth = _FakeAuth()..session = session;
    addTearDown(auth.events.close);
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: PasswordSetupPage(
          auth: auth,
          isRecovery: true,
          onRecoveryComplete: () => completed = true,
        ),
      ),
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nueva contraseña'),
      'test-password',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirmar contraseña'),
      'different-password',
    );
    await tester.tap(find.text('Continuar'));
    await tester.pump();
    expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
    expect(auth.updatedPassword, isNull);
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirmar contraseña'),
      'test-password',
    );
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(auth.updatedPassword, 'test-password');
    expect(auth.refreshes, 1);
    expect(completed, isTrue);
  });
}
