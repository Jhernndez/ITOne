import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itone/features/automations/demo_agenda.dart';

void main() {
  testWidgets(
    'separates prebookings, active appointments and human follow-up',
    (tester) async {
      (String, String)? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DemoAgenda(
                tenantId: 'sana',
                onOpenConversation: (account, conversation) =>
                    opened = (account, conversation),
                loadAgenda: (_) async => {
                  'installed': true,
                  'appointments': [],
                  'health_requests': [
                    {
                      'patient': 'Ana Ejemplo',
                      'patient_code': 'DEMO-001',
                      'action': 'Agendar valoración',
                      'status': 'Espera sábado',
                      'notes': null,
                      'account_id': 'assigned-number',
                      'conversation_id': 'patient-chat',
                    },
                  ],
                  'health_appointments': [
                    for (final status in ['Preagendada', 'Activa'])
                      {
                        'starts_at': '2030-01-02T14:00:00Z',
                        'doctor': 'Profesional Ejemplo',
                        'kind': 'terapia',
                        'patient': 'Luis Ejemplo',
                        'patient_code': 'DEMO-002',
                        'status': status,
                      },
                  ],
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Espera sábado'), findsOneWidget);
      expect(find.text('Preagendada'), findsOneWidget);
      expect(find.text('Activa'), findsOneWidget);
      expect(find.text('Programación del flujo de salud'), findsOneWidget);
      await tester.tap(find.text('Abrir conversación'));
      expect(opened, ('assigned-number', 'patient-chat'));
    },
  );

  testWidgets('shows fictional appointments for the selected tenant', (
    tester,
  ) async {
    String? tenant;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DemoAgenda(
            tenantId: 'sana',
            loadAgenda: (id) async {
              tenant = id;
              return {
                'installed': true,
                'appointments': [
                  {
                    'starts_at': '2030-01-02T14:00:00Z',
                    'doctor': 'Dra. Laura Ejemplo',
                    'patient': 'Ana Ejemplo',
                    'patient_code': 'DEMO-001',
                    'status': 'Reservada',
                  },
                ],
              };
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tenant, 'sana');
    expect(find.textContaining('Dra. Laura Ejemplo'), findsOneWidget);
    expect(find.textContaining('Ana Ejemplo'), findsOneWidget);
    expect(find.text('Reservada'), findsOneWidget);
  });

  testWidgets('explains when the demo has not been installed', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DemoAgenda(
            tenantId: 'other',
            loadAgenda: (_) async => {'installed': false},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Crea la demo de citas'), findsOneWidget);
  });
}
