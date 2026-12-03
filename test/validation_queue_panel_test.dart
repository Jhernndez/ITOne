import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:itone/features/automations/validation_queue.dart';
import 'package:itone/features/automations/validation_queue_panel.dart';

HumanValidation _item(int index) => HumanValidation.fromJson({
  'conversation_id': 'conversation-$index',
  'account_id': 'account-$index',
  'requested_at': DateTime.now()
      .toUtc()
      .subtract(const Duration(minutes: 135))
      .toIso8601String(),
  'updated_at': '2026-12-03T18:00:00.123456Z',
  'name': 'Paciente $index',
  'phone': '+5700$index',
  'account_name': 'Sede salud',
  'account_phone': '+57100',
  'flow_name': 'Agendamiento',
  'preview': 'Necesito validar mi autorización',
  'patient_fields': {
    'document': {'value': 'DEMO-$index'},
    'eps': {'value': 'EPS ficticia'},
    'coverage': {'value': 'EPS'},
    'last_appointment': {'value': '2026-12-10 09:00'},
  },
});

class _Repository implements ValidationRepository {
  @override
  SupabaseClient get client => throw UnsupportedError('No network client');
  List<HumanValidation> items = [_item(1)];
  final decisions = <(String, String, String, bool, String)>[];
  final loads = <(String, int)>[];
  String? failure;
  String? loadFailure;
  Completer<ValidationPage>? deferred;

  @override
  Future<ValidationPage> load(String tenantId, int offset) async {
    loads.add((tenantId, offset));
    if (loadFailure != null) throw PostgrestException(message: loadFailure!);
    if (deferred != null) return deferred!.future;
    return ValidationPage(
      total: items.length,
      items: items.skip(offset).take(20).toList(),
    );
  }

  @override
  Future<void> resolve(
    String tenantId,
    HumanValidation item, {
    required bool approve,
    String reason = '',
  }) async {
    if (failure != null) throw PostgrestException(message: failure!);
    decisions.add((
      tenantId,
      item.conversationId,
      item.updatedAt,
      approve,
      reason,
    ));
    items = items
        .where((row) => row.conversationId != item.conversationId)
        .toList();
  }

  @override
  void Function() watch(String tenantId, void Function() onChange) => () {};
}

Widget _app(
  _Repository repository, {
  ValueChanged<HumanValidation>? onOpen,
  String tenant = 'company',
}) => MaterialApp(
  home: Scaffold(
    appBar: AppBar(
      actions: [
        ValidationQueueButton(
          key: ValueKey(tenant),
          tenantId: tenant,
          repository: repository,
          onOpenConversation: onOpen ?? (_) {},
        ),
      ],
    ),
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byType(ValidationQueueButton));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'shows real patient data and opens the exact conversation and number',
    (tester) async {
      final repository = _Repository();
      HumanValidation? opened;
      await tester.pumpWidget(
        _app(repository, onOpen: (item) => opened = item),
      );
      await tester.pumpAndSettle();
      await _open(tester);
      expect(find.text('Paciente 1'), findsOneWidget);
      expect(find.text('EPS ficticia · EPS'), findsOneWidget);
      expect(find.textContaining('DEMO-1', findRichText: true), findsOneWidget);
      expect(find.text('Esperando: 2h 15m'), findsOneWidget);
      expect(find.text('Necesito validar mi autorización'), findsOneWidget);
      expect(find.text('Alta'), findsNothing);
      await tester.tap(find.byTooltip('Abrir conversación de Paciente 1'));
      await tester.pumpAndSettle();
      expect(opened?.conversationId, 'conversation-1');
      expect(opened?.accountId, 'account-1');
      expect(repository.decisions, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'approval requires confirmation and rejection requires a trimmed reason',
    (tester) async {
      final repository = _Repository()..items.add(_item(2));
      final stamp = repository.items[1].updatedAt;
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      await _open(tester);
      await tester.tap(find.byTooltip('Aprobar validación de Paciente 1'));
      await tester.pumpAndSettle();
      expect(repository.decisions, isEmpty);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(repository.decisions, isEmpty);
      await tester.tap(find.byTooltip('Aprobar validación de Paciente 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar aprobación'));
      await tester.pumpAndSettle();
      expect(repository.decisions.single.$4, isTrue);
      expect(find.text('Paciente 1'), findsNothing);
      await tester.tap(find.byTooltip('Rechazar validación de Paciente 2'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirmar rechazo'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), '  Falta autorización  ');
      await tester.pump();
      await tester.tap(find.text('Confirmar rechazo'));
      await tester.pumpAndSettle();
      expect(repository.decisions.last, (
        'company',
        'conversation-2',
        stamp,
        false,
        'Falta autorización',
      ));
      expect(find.text('No hay validaciones pendientes'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'stale decisions and loading failures remain visible without fake success',
    (tester) async {
      final repository = _Repository()
        ..failure = 'La validacion cambio o ya fue resuelta';
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      await _open(tester);
      await tester.tap(find.byTooltip('Aprobar validación de Paciente 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar aprobación'));
      await tester.pumpAndSettle();
      expect(find.text(repository.failure!), findsOneWidget);
      expect(find.text('Paciente 1'), findsOneWidget);
      expect(repository.decisions, isEmpty);
      repository.loadFailure = 'Permiso retirado';
      await tester.tap(find.byTooltip('Actualizar validaciones'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Permiso retirado'), findsOneWidget);
      expect(find.text('Paciente 1'), findsNothing);
      expect(find.text('No hay validaciones pendientes'), findsNothing);
      repository.loadFailure = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Paciente 1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'paginates all pending requests and recovers after resolving the final page',
    (tester) async {
      final repository = _Repository()
        ..items = List.generate(21, (i) => _item(i + 1));
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      await _open(tester);
      expect(find.text('1–20 de 21'), findsOneWidget);
      await tester.tap(find.byTooltip('Más validaciones'));
      await tester.pumpAndSettle();
      expect(find.text('21–21 de 21'), findsOneWidget);
      await tester.tap(find.byTooltip('Aprobar validación de Paciente 21'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar aprobación'));
      await tester.pumpAndSettle();
      expect(find.text('1–20 de 20'), findsOneWidget);
      expect(repository.loads.last.$2, 0);
      expect(repository.decisions.single.$2, 'conversation-21');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'fits mobile and discards a late response from the previous company',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _Repository();
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Validaciones'));
      await tester.pumpAndSettle();
      expect(find.text('Paciente 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final pending = repository.deferred = Completer<ValidationPage>();
      await tester.tap(find.byTooltip('Actualizar validaciones'));
      await tester.pump();
      await tester.tap(find.byTooltip('Aprobar validación de Paciente 1'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Aprobar validación'), findsOneWidget);
      final nextRepository = _Repository()..items = [];
      await tester.pumpWidget(_app(nextRepository, tenant: 'other'));
      await tester.pumpAndSettle();
      pending.complete(ValidationPage(total: 1, items: [_item(1)]));
      await tester.pumpAndSettle();
      expect(find.text('Paciente 1'), findsNothing);
      await tester.tap(find.byTooltip('Validaciones'));
      await tester.pumpAndSettle();
      expect(find.text('No hay validaciones pendientes'), findsOneWidget);
      expect(nextRepository.loads.every((load) => load.$1 == 'other'), isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
