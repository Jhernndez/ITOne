import 'package:supabase_flutter/supabase_flutter.dart';

import 'flow_graph.dart';

class SavedFlow {
  SavedFlow(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['name'] as String,
      revision = json['revision'] as int,
      publishedVersion = json['published_version'] as int?,
      graph = FlowGraph.fromJson(
        Map<String, dynamic>.from(json['draft'] as Map),
      );
  final String id;
  final String name;
  final int revision;
  final int? publishedVersion;
  final FlowGraph graph;
}

class FlowVersion {
  FlowVersion(Map<String, dynamic> json)
    : version = json['version'] as int,
      name = json['name'] as String,
      graph = FlowGraph.fromJson(
        Map<String, dynamic>.from(json['graph'] as Map),
      );
  final int version;
  final String name;
  final FlowGraph graph;
}

class FlowRepository {
  FlowRepository(this.client);
  final SupabaseClient client;
  Future<List<Map<String, dynamic>>> apiResources(String tenantId) async {
    final rows = await client
        .from('tenant_api_resources')
        .select(
          'id,name,http_method,path,integration_id,allow_automation_writes,'
          'tenant_api_integrations(id,name,base_url,auth_type)',
        )
        .eq('tenant_id', tenantId)
        .eq('enabled', true)
        .eq('enabled_for_automation', true)
        .order('name');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> apiIntegrations(String tenantId) async {
    final rows = await client
        .from('tenant_api_integrations')
        .select('id,name,base_url,auth_type,enabled')
        .eq('tenant_id', tenantId)
        .order('name');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  /// Creates a resource enabled for automation; writes stay blocked until an
  /// administrator authorizes them in Integraciones.
  Future<void> createApiResource(
    String tenantId,
    String integrationId, {
    required String name,
    required String method,
    required String path,
  }) async {
    await client
        .from('tenant_api_resources')
        .insert({
          'tenant_id': tenantId,
          'integration_id': integrationId,
          'name': name,
          'http_method': method,
          'path': path,
          'enabled': true,
          'enabled_for_automation': true,
          'allow_automation_writes': false,
        })
        .select('id')
        .single();
  }

  Future<Map<String, dynamic>> _internalApi(Map<String, dynamic> body) async {
    final response = await client.functions.invoke(
      'manage-internal-api',
      body: body,
    );
    final data = Map<String, dynamic>.from(response.data as Map);
    if (data['error'] != null) {
      throw FunctionException(status: response.status, details: data);
    }
    return data;
  }

  Future<Map<String, dynamic>> executeApiResource(
    String tenantId,
    String resourceId, {
    required Map<String, dynamic> query,
    Map<String, dynamic>? body,
  }) => _internalApi({
    'action': 'execute_resource',
    'tenant_id': tenantId,
    'resource_id': resourceId,
    'query': query,
    'body': ?body,
  });

  Future<String> fetchOpenApi(String tenantId, String url) async {
    final data = await _internalApi({
      'action': 'fetch_openapi',
      'tenant_id': tenantId,
      'url': url,
    });
    return data['text'] as String;
  }

  Future<Map<String, dynamic>?> apiDocument(
    String tenantId,
    String integrationId,
  ) async {
    final row = await client
        .from('tenant_api_documents')
        .select('source,document')
        .eq('tenant_id', tenantId)
        .eq('integration_id', integrationId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<void> saveApiDocument(
    String tenantId,
    String integrationId,
    String source,
    Map<String, dynamic> document,
  ) async {
    await client.from('tenant_api_documents').upsert({
      'tenant_id': tenantId,
      'integration_id': integrationId,
      'source': source,
      'document': document,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<List<SavedFlow>> list(String tenantId) async {
    final rows = await client
        .from('automation_flows')
        .select()
        .eq('tenant_id', tenantId)
        .order('updated_at', ascending: false);
    return rows.map(SavedFlow.new).toList();
  }

  Future<SavedFlow> save(
    String tenantId,
    SavedFlow? previous,
    String name,
    FlowGraph graph,
  ) async {
    final result = await client.rpc(
      'save_automation_flow',
      params: {
        'p_tenant_id': tenantId,
        'p_flow_id': previous?.id,
        'p_name': name,
        'p_graph': graph.toJson(),
        'p_expected_revision': previous?.revision,
      },
    );
    return SavedFlow(Map<String, dynamic>.from(result as Map));
  }

  Future<SavedFlow> publish(String tenantId, SavedFlow flow) async {
    final result = await client.rpc(
      'publish_automation_flow',
      params: {
        'p_tenant_id': tenantId,
        'p_flow_id': flow.id,
        'p_expected_revision': flow.revision,
      },
    );
    return SavedFlow(Map<String, dynamic>.from(result as Map));
  }

  Future<List<FlowVersion>> versions(String tenantId, String flowId) async {
    final rows = await client
        .from('automation_flow_versions')
        .select()
        .eq('tenant_id', tenantId)
        .eq('flow_id', flowId)
        .order('version', ascending: false);
    return rows.map(FlowVersion.new).toList();
  }

  Future<Map<String, dynamic>> exportBackup(
    String tenantId,
    String flowId,
  ) async {
    final result = await client.rpc(
      'export_automation_flow',
      params: {'p_tenant_id': tenantId, 'p_flow_id': flowId},
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<SavedFlow> restoreBackup(
    String tenantId,
    Map<String, dynamic> backup,
  ) async {
    final result = await client.rpc(
      'restore_automation_flow',
      params: {'p_tenant_id': tenantId, 'p_backup': backup},
    );
    return SavedFlow(Map<String, dynamic>.from(result as Map));
  }

  Future<void> deleteVersion(
    String tenantId,
    String flowId,
    int version,
  ) async {
    await client.rpc(
      'delete_automation_version',
      params: {
        'p_tenant_id': tenantId,
        'p_flow_id': flowId,
        'p_version': version,
      },
    );
  }

  Future<void> deleteFlow(String tenantId, SavedFlow flow) async {
    await client.rpc(
      'delete_automation_flow',
      params: {
        'p_tenant_id': tenantId,
        'p_flow_id': flow.id,
        'p_expected_revision': flow.revision,
      },
    );
  }
}
