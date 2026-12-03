import 'package:supabase_flutter/supabase_flutter.dart';

const patientFieldLabels = <String, String>{
  'name': 'Nombre del paciente',
  'document': 'Documento',
  'eps': 'EPS',
  'coverage': 'Tipo de atención',
  'last_appointment': 'Última cita programada',
  'appointment_status': 'Estado de la cita',
  'professional': 'Profesional',
};

class PatientProfile {
  const PatientProfile({
    this.fields = const {},
    this.revision = 0,
    this.patientSince,
  });

  final Map<String, dynamic> fields;
  final int revision;
  final DateTime? patientSince;

  factory PatientProfile.fromJson(Map<String, dynamic> json) => PatientProfile(
    fields: Map<String, dynamic>.from(json['fields'] as Map? ?? {}),
    revision: json['revision'] as int? ?? 0,
    patientSince: DateTime.tryParse(json['patient_since'] as String? ?? ''),
  );

  String? value(String field) {
    final entry = fields[field];
    return entry is Map ? entry['value'] as String? : null;
  }

  String source(String field) {
    final entry = fields[field];
    return switch (entry is Map ? entry['source'] : null) {
      'bot' => 'Declarado al bot',
      'api' => 'Respuesta de API',
      'history' => 'Historial confirmado',
      'manual' => 'Editado por el equipo',
      _ => '',
    };
  }
}

class PatientSuggestion {
  const PatientSuggestion(
    this.field,
    this.value,
    this.messageId,
    this.evidence,
  );
  final String field;
  final String value;
  final String messageId;
  final String evidence;
}

List<PatientSuggestion> patientHistorySuggestions(
  List<Map<String, dynamic>> messages,
) {
  final suggestions = <String, PatientSuggestion>{};
  Map<String, dynamic>? previous;
  for (final message in messages) {
    final text = (message['body'] as String? ?? '').trim();
    if (message['original_message_id'] != null) continue;
    if (message['direction'] == 'inbound' &&
        message['message_type'] == 'text' &&
        message['id'] is String) {
      void add(String field, String value) {
        if (value.isNotEmpty && value.length <= 300) {
          suggestions[field] = PatientSuggestion(
            field,
            value,
            message['id'] as String,
            text,
          );
        }
      }

      final document = RegExp(
        r'^(?:mi\s+)?(?:c[eé]dula|documento)(?:\s+es)?\s*[:#]?\s*((?:CC|CE|TI|PA)\s*[\d. -]{5,24}|[\d. -]{5,24}|DEMO-\d{3})$',
        caseSensitive: false,
      ).firstMatch(text);
      if (document != null) add('document', document[1]!.trim());
      final eps = RegExp(
        r'^(?:mi\s+)?EPS(?:\s+es)?\s*:\s*([^\n]{2,100})$',
        caseSensitive: false,
      ).firstMatch(text);
      if (eps != null) add('eps', eps[1]!.trim());

      final prompt = (previous?['body'] as String? ?? '').toLowerCase();
      if (previous?['direction'] == 'outbound' &&
          previous?['message_type'] == 'text') {
        if (RegExp(
              r'(?:indica|escribe|cu[aá]l|ingresa|comparte|env[ií]a).*(?:c[eé]dula|documento)',
            ).hasMatch(prompt) &&
            RegExp(
              r'^(?:(?:CC|CE|TI|PA)\s*)?(?:[\d. -]{5,24}|DEMO-\d{3})$',
              caseSensitive: false,
            ).hasMatch(text)) {
          add('document', text);
        }
        if (RegExp(
              r'(?:indica|escribe|cu[aá]l|ingresa|comparte).*(?:tu eps|la eps)',
            ).hasMatch(prompt) &&
            !prompt.contains('particular') &&
            text.length <= 100) {
          add('eps', text);
        }
        if (prompt.contains('eps') &&
            prompt.contains('particular') &&
            ['eps', 'particular'].contains(text.toLowerCase())) {
          add('coverage', text.toLowerCase() == 'eps' ? 'EPS' : 'Particular');
        }
      }
    }
    previous = message;
  }
  return suggestions.values.toList();
}

class PatientProfileRepository {
  PatientProfileRepository(this.client);
  final SupabaseClient client;

  Future<PatientProfile> load(String tenantId, String conversationId) async {
    final data = await client.rpc(
      'get_whatsapp_patient_profile',
      params: {'p_tenant_id': tenantId, 'p_conversation_id': conversationId},
    );
    return PatientProfile.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<PatientProfile> save(
    String tenantId,
    String conversationId,
    Map<String, String?> values,
    int revision, {
    String? messageId,
  }) async {
    final data = await client.rpc(
      'save_whatsapp_patient_profile',
      params: {
        'p_tenant_id': tenantId,
        'p_conversation_id': conversationId,
        'p_values': values,
        'p_expected_revision': revision,
        'p_message_id': messageId,
      },
    );
    return PatientProfile.fromJson(Map<String, dynamic>.from(data as Map));
  }
}
