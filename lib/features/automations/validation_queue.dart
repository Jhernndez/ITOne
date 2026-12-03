import 'package:supabase_flutter/supabase_flutter.dart';

import '../whatsapp/patient_profile.dart';

class HumanValidation {
  HumanValidation.fromJson(Map<String, dynamic> json)
    : conversationId = json['conversation_id'] as String,
      accountId = json['account_id'] as String,
      requestedAt = json['requested_at'] as String,
      updatedAt = json['updated_at'] as String,
      name = json['name'] as String,
      phone = json['phone'] as String,
      accountName = json['account_name'] as String,
      accountPhone = json['account_phone'] as String?,
      flowName = json['flow_name'] as String?,
      preview = json['preview'] as String?,
      patient = PatientProfile.fromJson({'fields': json['patient_fields']});

  final String conversationId;
  final String accountId;
  final String requestedAt;
  final String updatedAt;
  final String name;
  final String phone;
  final String accountName;
  final String? accountPhone;
  final String? flowName;
  final String? preview;
  final PatientProfile patient;
}

class ValidationPage {
  const ValidationPage({required this.total, required this.items});
  final int total;
  final List<HumanValidation> items;
}

class ValidationRepository {
  ValidationRepository(this.client);
  final SupabaseClient client;

  Future<ValidationPage> load(String tenantId, int offset) async {
    final json = Map<String, dynamic>.from(
      await client.rpc(
        'list_whatsapp_validations',
        params: {'p_tenant_id': tenantId, 'p_limit': 20, 'p_offset': offset},
      ) as Map,
    );
    return ValidationPage(
      total: json['total'] as int,
      items: (json['items'] as List)
          .map(
            (item) => HumanValidation.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
    );
  }

  Future<void> resolve(
    String tenantId,
    HumanValidation item, {
    required bool approve,
    String reason = '',
  }) async {
    await client.rpc(
      'resolve_whatsapp_validation',
      params: {
        'p_tenant_id': tenantId,
        'p_conversation_id': item.conversationId,
        'p_expected_updated_at': item.updatedAt,
        'p_action': approve ? 'approve' : 'deny',
        'p_reason': reason,
      },
    );
  }

  void Function() watch(String tenantId, void Function() onChange) {
    final channel = client
        .channel('validations-$tenantId-${identityHashCode(this)}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'whatsapp_bot_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'tenant_id',
            value: tenantId,
          ),
          callback: (_) => onChange(),
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed) onChange();
        });
    return () {
      client.removeChannel(channel);
    };
  }
}
