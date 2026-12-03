import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:itone/features/whatsapp/patient_profile.dart';
import 'package:itone/features/whatsapp/patient_profile_panel.dart';

class _Repository implements PatientProfileRepository {
  @override
  SupabaseClient get client =>
      throw UnsupportedError('No network client in this fake');
  PatientProfile profile = const PatientProfile();
  (String, String, Map<String, String?>, int, String?)? saved;
  bool fails = false;
  @override
  Future<PatientProfile> load(String tenantId, String conversationId) async =>
      profile;
  @override
  Future<PatientProfile> save(
    String tenantId,
    String conversationId,
    Map<String, String?> values,
    int revision, {
    String? messageId,
  }) async {
    if (fails) throw const PostgrestException(message: 'La ficha cambio');
    saved = (tenantId, conversationId, values, revision, messageId);
    profile = PatientProfile(
      revision: revision + 1,
      fields: {
        ...profile.fields,
        for (final entry in values.entries)
          entry.key: {
            'value': entry.value,
            'source': messageId == null ? 'manual' : 'history',
          },
      },
    );
    return profile;
  }
}

void main() {
  testWidgets(
    'name and telephone open the patient profile, refresh remains independent',
    (tester) async {
      var opens = 0, refreshes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientChatHeader(
              name: 'Paciente ficticio',
              phone: '123456',
              onOpenProfile: () => opens++,
              onRefresh: () => refreshes++,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Paciente ficticio'));
      await tester.tap(find.text('123456'));
      await tester.tap(find.byTooltip('Actualizar mensajes'));
      expect(opens, 2);
      expect(refreshes, 1);
    },
  );

  testWidgets(
    'history stays a suggestion until confirmed, scoped to the current conversation',
    (tester) async {
      final repository = _Repository();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 350,
              child: PatientProfilePanel(
                tenantId: 'company',
                conversationId: 'conversation',
                contactName: 'Paciente ficticio',
                phone: '123456',
                onClose: () {},
                repository: repository,
                messages: const [
                  {
                    'id': 'message',
                    'direction': 'inbound',
                    'message_type': 'text',
                    'body': 'Mi cédula es 12345678',
                  },
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.saved, isNull);
      final button = find.text('Confirmar dato');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(repository.saved?.$1, 'company');
      expect(repository.saved?.$2, 'conversation');
      expect(repository.saved?.$3, {'document': '12345678'});
      expect(repository.saved?.$4, 0);
      expect(repository.saved?.$5, 'message');
      expect(find.text('Confirmar dato'), findsNothing);
      expect(find.text('Historial confirmado'), findsOneWidget);
    },
  );

  testWidgets(
    'editing persists only changed fields and reports a conflict without fake success',
    (tester) async {
      final repository = _Repository()..fails = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientProfilePanel(
              tenantId: 'company',
              conversationId: 'conversation',
              contactName: 'Paciente ficticio',
              phone: '123456',
              messages: const [],
              onClose: () {},
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Documento'),
        '12345678',
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(repository.saved, isNull);
      expect(find.textContaining('No se pudo guardar.'), findsOneWidget);
      expect(find.text('Editado por el equipo'), findsNothing);
    },
  );
}
