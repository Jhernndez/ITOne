import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:itone/features/agenda/agenda_calendar.dart';
import 'package:itone/features/agenda/agenda_page.dart';
import 'package:itone/features/agenda/agenda_repository.dart';

final _apiConfig = AgendaApiConfig.fromJson({
  'events': {
    'resource_id': 'r-events',
    'from_param': 'desde',
    'to_param': 'hasta',
    'filter_param': 'doctor',
    'fields': {'id': 'id', 'start': 'inicio', 'title': 'titulo'},
  },
  'filters': {
    'resource_id': 'r-doctors',
    'value_field': 'id',
    'label_field': 'nombre',
    'label': 'Doctor',
  },
  'create': {
    'resource_id': 'r-create',
    'fields': {'start': 'inicio', 'title': 'motivo', 'filter': 'doctor_id'},
  },
  'cancel': {'resource_id': 'r-cancel', 'id_param': 'id'},
});

class _Repository extends AgendaRepository {
  _Repository(this.current)
    : super(
        SupabaseClient(
          'https://example.test',
          'test',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  AgendaSettings current;
  final List<({DateTime from, DateTime to, String? filter})> loads = [];
  final List<Map<String, Object?>> creates = [];
  final List<String> cancels = [];
  final List<(AgendaSourceKind, AgendaApiConfig)> saves = [];
  AgendaWriteResult createResult = const AgendaWriteResult(ok: true);
  Object? sampleBody;

  @override
  Future<AgendaSettings> settings(String tenantId) async => current;

  @override
  Future<List<AgendaResource>> resources(String tenantId) async => [
    AgendaResource({
      'id': 'r-events',
      'name': 'Listar citas',
      'http_method': 'GET',
      'path': '/citas',
    }),
    AgendaResource({
      'id': 'r-create',
      'name': 'Crear cita',
      'http_method': 'POST',
      'path': '/citas',
    }),
  ];

  @override
  Future<AgendaApiConfig> saveSettings(
    String tenantId,
    AgendaSourceKind kind,
    AgendaApiConfig config,
  ) async {
    saves.add((kind, config));
    current = AgendaSettings(kind: kind, config: config);
    return config;
  }

  @override
  Future<AgendaEventsPage> events(
    String tenantId, {
    required DateTime from,
    required DateTime to,
    String? filter,
  }) async {
    loads.add((from: from, to: to, filter: filter));
    return AgendaEventsPage([
      if (filter == null || filter.isEmpty || filter == 'd1')
        AgendaEvent.fromJson({
          'id': '7',
          'start': '2026-12-16T09:00',
          'end': '2026-12-16T09:30',
          'title': 'Control Ana',
          'filter': 'Dra. Ruiz',
        }),
    ]);
  }

  @override
  Future<List<AgendaFilterOption>> filters(String tenantId) async => const [
    AgendaFilterOption('d1', 'Dra. Ruiz'),
    AgendaFilterOption('d2', 'Dr. Gómez'),
  ];

  @override
  Future<AgendaWriteResult> createEvent(
    String tenantId, {
    required String idempotencyKey,
    required DateTime start,
    required DateTime end,
    required String title,
    String? filter,
    String notes = '',
  }) async {
    creates.add({
      'key': idempotencyKey,
      'start': start,
      'end': end,
      'title': title,
      'filter': filter,
    });
    return createResult;
  }

  @override
  Future<AgendaWriteResult> cancelEvent(
    String tenantId, {
    required String idempotencyKey,
    required String eventId,
  }) async {
    cancels.add(eventId);
    return const AgendaWriteResult(ok: true);
  }

  @override
  Future<Object?> sample(
    String tenantId,
    String resourceId,
    Map<String, dynamic> query,
  ) async => sampleBody;
}

Future<void> _pump(WidgetTester tester, _Repository repository) async {
  tester.view.physicalSize = const Size(1500, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: AgendaPage(
            tenantId: 't1',
            canConfigure: true,
            repository: repository,
            today: DateTime(2026, 12, 16),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _title(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('agenda-title'))).data!;

void main() {
  test('calendar ranges, titles and parsing', () {
    final day = DateTime(2026, 12, 16);
    final week = agendaRange(AgendaView.week, day);
    expect(week.from, DateTime(2026, 12, 14));
    expect(week.to, DateTime(2026, 12, 20));
    final month = agendaRange(AgendaView.month, day);
    expect(month.from, DateTime(2026, 11, 30));
    expect(month.to, DateTime(2027, 1, 10));
    expect(agendaTitle(AgendaView.week, day), '14 – 20 de diciembre 2026');
    expect(
      agendaTitle(AgendaView.week, DateTime(2026, 12, 30)),
      '28 dic 2026 – 3 ene 2027',
    );
    expect(agendaTitle(AgendaView.month, day), 'Diciembre 2026');
    expect(shiftAnchor(AgendaView.month, DateTime(2026, 1, 31), 1).month, 2);

    final allDay = AgendaEvent.fromJson({'id': 'row-1', 'start': '2026-12-15'});
    expect(allDay.allDay, isTrue);
    expect(allDay.cancellable, isFalse);
    final utc = AgendaEvent.fromJson({
      'id': '1',
      'start': '2026-12-15T14:00:00Z',
    });
    expect(utc.start.isUtc, isFalse);
    expect(utc.start, DateTime.utc(2026, 12, 15, 14).toLocal());

    final list = sampleList({
      'total': 1,
      'data': [
        {
          'id': 1,
          'fecha_inicio': 'x',
          'doctor': {'nombre': 'Ruiz'},
          'tags': [],
        },
      ],
    })!;
    expect(list.path, 'data');
    final paths = samplePaths(list.items.first);
    expect(paths, ['id', 'fecha_inicio', 'doctor.nombre']);
    expect(guessPath(paths, ['inicio']), 'fecha_inicio');
    expect(guessPath(paths, ['doctor']), 'doctor.nombre');
  });

  testWidgets('calendar stays visible without a source and navigates', (
    tester,
  ) async {
    final repository = _Repository(AgendaSettings.fromJson(null));
    await _pump(tester, repository);
    expect(find.textContaining('Elige el origen de la agenda'), findsOneWidget);
    expect(_title(tester), '14 – 20 de diciembre 2026');
    expect(find.text('Sin citas'), findsNWidgets(7));

    await tester.tap(find.byKey(const Key('agenda-next')));
    await tester.pumpAndSettle();
    expect(_title(tester), '21 – 27 de diciembre 2026');
    await tester.tap(find.text('Mes'));
    await tester.pumpAndSettle();
    expect(_title(tester), 'Diciembre 2026');
    await tester.tap(find.byKey(const Key('agenda-next')));
    await tester.pumpAndSettle();
    expect(_title(tester), 'Enero 2027');
    await tester.tap(find.text('Año'));
    await tester.pumpAndSettle();
    expect(_title(tester), '2027');
    await tester.tap(find.byKey(const Key('agenda-month-3')));
    await tester.pumpAndSettle();
    expect(_title(tester), 'Marzo 2027');
    await tester.tap(find.byKey(const Key('agenda-today')));
    await tester.pumpAndSettle();
    expect(_title(tester), 'Diciembre 2026');
    expect(repository.loads, isEmpty);
  });

  testWidgets('API source lists, filters, creates and cancels appointments', (
    tester,
  ) async {
    final repository = _Repository(
      AgendaSettings(kind: AgendaSourceKind.api, config: _apiConfig),
    );
    await _pump(tester, repository);
    expect(repository.loads.single.from, DateTime(2026, 12, 14));
    expect(repository.loads.single.to, DateTime(2026, 12, 20));
    expect(find.text('Control Ana'), findsOneWidget);

    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dr. Gómez').last);
    await tester.pumpAndSettle();
    expect(repository.loads.last.filter, 'd2');
    expect(find.text('Control Ana'), findsNothing);

    await tester.tap(find.text('Mes'));
    await tester.pumpAndSettle();
    expect(repository.loads.last.from, DateTime(2026, 11, 30));
    expect(repository.loads.last.filter, 'd2');

    await tester.tap(find.byKey(const Key('agenda-new')));
    await tester.pumpAndSettle();
    expect(find.text('Miércoles 16 de diciembre de 2026'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('agenda-new-title')), 'Ana');
    await tester.tap(find.byKey(const Key('agenda-new-save')));
    await tester.pumpAndSettle();
    final created = repository.creates.single;
    expect(created['start'], DateTime(2026, 12, 16, 9));
    expect(created['end'], DateTime(2026, 12, 16, 9, 30));
    expect(created['filter'], 'd2');
    expect(created['title'], 'Ana');
  });

  testWidgets(
    'uncertain creation is never retried and cancel needs confirmation',
    (tester) async {
      final repository =
          _Repository(
              AgendaSettings(kind: AgendaSourceKind.api, config: _apiConfig),
            )
            ..createResult = const AgendaWriteResult(
              ok: false,
              uncertain: true,
              message: 'Tiempo de espera agotado',
            );
      await _pump(tester, repository);

      await tester.tap(find.byKey(const Key('agenda-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('agenda-new-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dra. Ruiz').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('agenda-new-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('No sabemos si la API'), findsOneWidget);
      expect(find.byKey(const Key('agenda-new-save')), findsNothing);
      expect(repository.creates, hasLength(1));
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      expect(repository.loads, hasLength(2));

      await tester.tap(find.text('Control Ana'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('agenda-cancel-event')));
      await tester.pumpAndSettle();
      expect(repository.cancels, isEmpty);
      expect(find.textContaining('¿Seguro'), findsOneWidget);
      await tester.tap(find.byKey(const Key('agenda-cancel-event')));
      await tester.pumpAndSettle();
      expect(repository.cancels, ['7']);
      expect(repository.loads, hasLength(3));
    },
  );

  testWidgets('choosing API opens the visual mapping and saves it', (
    tester,
  ) async {
    final repository = _Repository(AgendaSettings.fromJson(null))
      ..sampleBody = {
        'data': [
          {
            'id': 7,
            'inicio': '2026-12-16T09:00',
            'paciente': {'nombre': 'Ana'},
            'doctor': 'Ruiz',
          },
        ],
      };
    await _pump(tester, repository);
    await tester.tap(find.text('Sin origen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('API externa').last);
    await tester.pumpAndSettle();
    expect(find.text('Agenda desde una API externa'), findsOneWidget);

    await tester.tap(find.byKey(const Key('agenda-settings-events-resource')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Listar citas — GET /citas').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agenda-settings-test-events')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Se recibieron 1 citas en «data»'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('agenda-settings-save')));
    await tester.pumpAndSettle();

    final (kind, config) = repository.saves.single;
    expect(kind, AgendaSourceKind.api);
    expect(config.eventsResourceId, 'r-events');
    expect(config.eventsListPath, 'data');
    expect(config.eventFields['start'], 'inicio');
    expect(config.eventFields['id'], 'id');
    expect(config.eventFields['filter'], 'doctor');
    expect(config.createResourceId, '');
    expect(find.text('Agenda desde una API externa'), findsNothing);
    expect(find.text('API externa'), findsOneWidget);
    expect(repository.loads, hasLength(1));
  });
}
