import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'agenda_calendar.dart';

class AgendaSettings {
  AgendaSettings({required this.kind, required this.config});

  factory AgendaSettings.fromJson(Map<String, dynamic>? json) => AgendaSettings(
    kind: agendaSourceKind(json?['source_kind']),
    config: AgendaApiConfig.fromJson(json?['config']),
  );

  final AgendaSourceKind kind;
  final AgendaApiConfig config;
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

String _text(Object? value) => value is String ? value : '';

/// Mirrors `normalizeAgendaConfig` in `supabase/functions/_shared/agenda.ts`.
class AgendaApiConfig {
  AgendaApiConfig({
    this.eventsResourceId = '',
    this.eventsListPath = '',
    this.fromParam = 'desde',
    this.toParam = 'hasta',
    this.filterParam = '',
    this.dateFormat = 'date',
    Map<String, String>? eventFields,
    this.filtersResourceId = '',
    this.filtersListPath = '',
    this.filterValueField = '',
    this.filterLabelField = '',
    this.filterLabel = '',
    this.createResourceId = '',
    Map<String, String>? createFields,
    this.cancelResourceId = '',
    this.cancelIdParam = '',
    this.cancelLocation = 'query',
  }) : eventFields = {
         for (final key in eventFieldKeys) key: eventFields?[key] ?? '',
       },
       createFields = {
         for (final key in createFieldKeys) key: createFields?[key] ?? '',
       };

  factory AgendaApiConfig.fromJson(Object? raw) {
    final json = _map(raw);
    final events = _map(json['events']);
    final filters = _map(json['filters']);
    final create = _map(json['create']);
    final cancel = _map(json['cancel']);
    final hasEvents = json['events'] is Map;
    return AgendaApiConfig(
      eventsResourceId: _text(events['resource_id']),
      eventsListPath: _text(events['list_path']),
      fromParam: hasEvents ? _text(events['from_param']) : 'desde',
      toParam: hasEvents ? _text(events['to_param']) : 'hasta',
      filterParam: _text(events['filter_param']),
      dateFormat: events['date_format'] == 'datetime' ? 'datetime' : 'date',
      eventFields: _map(events['fields'])
          .map((key, value) => MapEntry(key, _text(value))),
      filtersResourceId: _text(filters['resource_id']),
      filtersListPath: _text(filters['list_path']),
      filterValueField: _text(filters['value_field']),
      filterLabelField: _text(filters['label_field']),
      filterLabel: _text(filters['label']),
      createResourceId: _text(create['resource_id']),
      createFields: _map(create['fields'])
          .map((key, value) => MapEntry(key, _text(value))),
      cancelResourceId: _text(cancel['resource_id']),
      cancelIdParam: _text(cancel['id_param']),
      cancelLocation: cancel['location'] == 'body' ? 'body' : 'query',
    );
  }

  static const eventFieldKeys = [
    'id',
    'start',
    'end',
    'title',
    'filter',
    'status',
    'detail',
  ];
  static const createFieldKeys = ['start', 'end', 'title', 'filter', 'notes'];

  final String eventsResourceId;
  final String eventsListPath;
  final String fromParam;
  final String toParam;
  final String filterParam;
  final String dateFormat;
  final Map<String, String> eventFields;
  final String filtersResourceId;
  final String filtersListPath;
  final String filterValueField;
  final String filterLabelField;
  final String filterLabel;
  final String createResourceId;
  final Map<String, String> createFields;
  final String cancelResourceId;
  final String cancelIdParam;
  final String cancelLocation;

  bool get canList =>
      eventsResourceId.isNotEmpty && (eventFields['start'] ?? '').isNotEmpty;
  bool get hasFilters =>
      filtersResourceId.isNotEmpty && filterValueField.isNotEmpty;
  bool get canCreate =>
      createResourceId.isNotEmpty && (createFields['start'] ?? '').isNotEmpty;
  bool get canCancel => cancelResourceId.isNotEmpty && cancelIdParam.isNotEmpty;
  String get filterName => filterLabel.isEmpty ? 'Filtro' : filterLabel;

  Map<String, dynamic> toJson() => {
    'events': {
      'resource_id': eventsResourceId,
      'list_path': eventsListPath,
      'from_param': fromParam,
      'to_param': toParam,
      'filter_param': filterParam,
      'date_format': dateFormat,
      'fields': eventFields,
    },
    'filters': {
      'resource_id': filtersResourceId,
      'list_path': filtersListPath,
      'value_field': filterValueField,
      'label_field': filterLabelField,
      'label': filterLabel,
    },
    'create': {'resource_id': createResourceId, 'fields': createFields},
    'cancel': {
      'resource_id': cancelResourceId,
      'id_param': cancelIdParam,
      'location': cancelLocation,
    },
  };
}

class AgendaFilterOption {
  const AgendaFilterOption(this.value, this.label);
  final String value;
  final String label;
}

class AgendaEventsPage {
  const AgendaEventsPage(
    this.events, {
    this.skipped = 0,
    this.truncated = false,
  });
  final List<AgendaEvent> events;
  final int skipped;
  final bool truncated;
}

class AgendaResource {
  AgendaResource(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = '${json['name'] ?? ''}',
      method = '${json['http_method'] ?? 'GET'}',
      path = '${json['path'] ?? ''}',
      integration = '${_map(json['tenant_api_integrations'])['name'] ?? ''}';
  final String id;
  final String name;
  final String method;
  final String path;
  final String integration;

  String get label => '$name — $method $path';
}

/// Result of a write the user asked for. `uncertain` means the request may
/// have reached the API: it is never retried automatically.
class AgendaWriteResult {
  const AgendaWriteResult({
    required this.ok,
    this.uncertain = false,
    this.message = '',
  });
  final bool ok;
  final bool uncertain;
  final String message;
}

class AgendaException implements Exception {
  AgendaException(this.message);
  final String message;
  @override
  String toString() => message;
}

String newIdempotencyKey() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class AgendaRepository {
  AgendaRepository(this.client);
  final SupabaseClient client;

  Future<AgendaSettings> settings(String tenantId) async {
    final row = await client
        .from('tenant_agenda_settings')
        .select('source_kind,config')
        .eq('tenant_id', tenantId)
        .maybeSingle();
    return AgendaSettings.fromJson(row);
  }

  Future<List<AgendaResource>> resources(String tenantId) async {
    final rows = await client
        .from('tenant_api_resources')
        .select('id,name,http_method,path,tenant_api_integrations(name)')
        .eq('tenant_id', tenantId)
        .eq('enabled', true)
        .order('name');
    return rows.map((row) => AgendaResource(Map.from(row))).toList();
  }

  Future<Map<String, dynamic>> _invoke(
    String function,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await client.functions.invoke(function, body: body);
      final data = _map(response.data);
      if (data['error'] != null) throw AgendaException('${data['error']}');
      return data;
    } on FunctionException catch (error) {
      final details = _map(error.details);
      final message = details['error'] ?? error.reasonPhrase;
      if (details['outcome'] == 'unknown') {
        throw AgendaUncertainException('$message');
      }
      throw AgendaException(
        '${message ?? 'No fue posible consultar la agenda'}',
      );
    }
  }

  Future<AgendaApiConfig> saveSettings(
    String tenantId,
    AgendaSourceKind kind,
    AgendaApiConfig config,
  ) async {
    final data = await _invoke('agenda', {
      'action': 'save_settings',
      'tenant_id': tenantId,
      'source_kind': kind.name,
      'config': config.toJson(),
    });
    return AgendaApiConfig.fromJson(data['config']);
  }

  Future<AgendaEventsPage> events(
    String tenantId, {
    required DateTime from,
    required DateTime to,
    String? filter,
  }) async {
    final data = await _invoke('agenda', {
      'action': 'list_events',
      'tenant_id': tenantId,
      'from': isoDay(from),
      'to': isoDay(to),
      'offset': utcOffset(DateTime.now().timeZoneOffset),
      if (filter != null && filter.isNotEmpty) 'filter': filter,
    });
    final events = <AgendaEvent>[];
    for (final row in (data['events'] as List? ?? const [])) {
      try {
        events.add(AgendaEvent.fromJson(_map(row)));
      } on FormatException {
        // The backend already validates dates; ignore anything unparseable.
      }
    }
    return AgendaEventsPage(
      events,
      skipped: (data['skipped'] as num?)?.toInt() ?? 0,
      truncated: data['truncated'] == true,
    );
  }

  Future<List<AgendaFilterOption>> filters(String tenantId) async {
    final data = await _invoke('agenda', {
      'action': 'list_filters',
      'tenant_id': tenantId,
    });
    return [
      for (final row in (data['options'] as List? ?? const []))
        AgendaFilterOption('${_map(row)['value']}', '${_map(row)['label']}'),
    ];
  }

  Future<AgendaWriteResult> _write(Map<String, dynamic> body) async {
    try {
      final data = await _invoke('agenda', body);
      return AgendaWriteResult(ok: data['ok'] == true);
    } on AgendaUncertainException catch (error) {
      return AgendaWriteResult(
        ok: false,
        uncertain: true,
        message: error.message,
      );
    } on AgendaException catch (error) {
      return AgendaWriteResult(ok: false, message: error.message);
    }
  }

  Future<AgendaWriteResult> createEvent(
    String tenantId, {
    required String idempotencyKey,
    required DateTime start,
    required DateTime end,
    required String title,
    String? filter,
    String notes = '',
  }) => _write({
    'action': 'create_event',
    'tenant_id': tenantId,
    'idempotency_key': idempotencyKey,
    'start': isoWithOffset(start),
    'end': isoWithOffset(end),
    'title': title,
    'filter': ?filter,
    'notes': notes,
  });

  Future<AgendaWriteResult> cancelEvent(
    String tenantId, {
    required String idempotencyKey,
    required String eventId,
  }) => _write({
    'action': 'cancel_event',
    'tenant_id': tenantId,
    'idempotency_key': idempotencyKey,
    'event_id': eventId,
  });

  /// Sample call used by administrators while mapping fields.
  Future<Object?> sample(
    String tenantId,
    String resourceId,
    Map<String, dynamic> query,
  ) async {
    final data = await _invoke('manage-internal-api', {
      'action': 'execute_resource',
      'tenant_id': tenantId,
      'resource_id': resourceId,
      'query': query,
    });
    if (data['ok'] != true) {
      throw AgendaException('La API respondió HTTP ${data['status_code']}');
    }
    return data['body'];
  }
}

class AgendaUncertainException extends AgendaException {
  AgendaUncertainException(super.message);
}
