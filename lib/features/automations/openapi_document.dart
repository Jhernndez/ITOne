import 'dart:convert';

import 'package:yaml/yaml.dart';

import 'api_block_config.dart';

const supportedApiMethods = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'];

class OpenApiParameter {
  OpenApiParameter({
    required this.name,
    required this.location,
    required this.type,
    this.required = false,
    this.description = '',
    this.example,
  });
  final String name;

  /// query, path, header, cookie, body or formData.
  final String location;
  final String type;
  final bool required;
  final String description;
  final String? example;
  bool get simple => !['object', 'array'].contains(type);
}

class OpenApiSecurity {
  OpenApiSecurity({
    required this.name,
    required this.label,
    this.itoneType,
    this.reason = '',
  });
  final String name;
  final String label;

  /// Matching ITOne integration auth type, or null when not supported yet.
  final String? itoneType;
  final String reason;
  bool get compatible => itoneType != null;
}

class OpenApiOperation {
  OpenApiOperation({
    required this.method,
    required this.path,
    this.operationId = '',
    this.summary = '',
    this.description = '',
    this.deprecated = false,
    this.parameters = const [],
    this.bodyFields = const [],
    this.bodyNote = '',
    this.responseFields = const [],
    this.security = const [],
  });
  final String method;
  final String path;
  final String operationId;
  final String summary;
  final String description;
  final bool deprecated;
  final List<OpenApiParameter> parameters;
  final List<OpenApiParameter> bodyFields;
  final String bodyNote;
  final List<ResponseField> responseFields;
  final List<String> security;

  String get title => summary.isNotEmpty
      ? summary
      : operationId.isNotEmpty
      ? operationId
      : '$method $path';
  List<OpenApiParameter> get query =>
      parameters.where((p) => p.location == 'query').toList();

  /// Reasons that prevent ITOne from running this operation today.
  List<String> get blockers => [
    if (path.contains('{'))
      'Usa parámetros dentro de la ruta (${path.split('/').where((p) => p.startsWith('{')).join(', ')}). ITOne aún no los reemplaza; necesita una ruta fija.',
    if (parameters.any((p) => p.location == 'formData'))
      'Envía formularios; ITOne solo envía JSON.',
    if (parameters.any(
      (p) => (p.location == 'header' || p.location == 'cookie') && p.required,
    ))
      'Exige encabezados o cookies propios que ITOne aún no envía.',
    if (bodyNote.isNotEmpty) bodyNote,
  ];
}

class OpenApiDocument {
  OpenApiDocument._(
    this.json, {
    required this.title,
    required this.version,
    required this.specVersion,
    required this.servers,
    required this.operations,
    required this.security,
  });
  final Map<String, dynamic> json;
  final String title;
  final String version;
  final String specVersion;
  final List<String> servers;
  final List<OpenApiOperation> operations;
  final List<OpenApiSecurity> security;

  static OpenApiDocument parse(String text) {
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      try {
        decoded = _plain(loadYaml(text));
      } catch (_) {
        throw const FormatException(
          'No se pudo leer el archivo: no es JSON ni YAML válido.',
        );
      }
    }
    if (decoded is! Map) {
      throw const FormatException(
        'El archivo no es una especificación OpenAPI/Swagger.',
      );
    }
    return OpenApiDocument.fromJson(Map<String, dynamic>.from(decoded));
  }

  factory OpenApiDocument.fromJson(Map<String, dynamic> json) {
    final openapi = json['openapi'];
    final swagger = json['swagger'];
    final v3 = openapi is String && openapi.startsWith('3.');
    final v2 = '$swagger' == '2.0';
    if (!v3 && !v2) {
      throw const FormatException(
        'No es una especificación compatible. ITOne admite OpenAPI 3.x y Swagger 2.0.',
      );
    }
    if (json['paths'] is! Map) {
      throw const FormatException('La documentación no define rutas (paths).');
    }
    final reader = _Reader(json);
    final info = json['info'] is Map ? json['info'] as Map : const {};
    final servers = <String>[
      if (v3 && json['servers'] is List)
        for (final server in json['servers'] as List)
          if (server is Map && server['url'] is String) server['url'] as String,
      if (v2 && json['host'] is String)
        'https://${json['host']}${json['basePath'] is String ? json['basePath'] : ''}',
    ];
    final schemes =
        (v3
                ? (json['components'] is Map
                      ? (json['components'] as Map)['securitySchemes']
                      : null)
                : json['securityDefinitions'])
            as Object?;
    final security = <OpenApiSecurity>[
      if (schemes is Map)
        for (final entry in schemes.entries)
          _security('${entry.key}', reader.resolve(entry.value)),
    ];
    final operations = <OpenApiOperation>[];
    for (final pathEntry in (json['paths'] as Map).entries) {
      final path = '${pathEntry.key}';
      final item = reader.resolve(pathEntry.value);
      if (item is! Map) continue;
      final shared = item['parameters'] is List
          ? item['parameters'] as List
          : [];
      for (final method in supportedApiMethods) {
        final raw = item[method.toLowerCase()];
        if (raw is! Map) continue;
        operations.add(
          reader.operation(method, path, raw, shared, v3, json['security']),
        );
        if (operations.length >= 500) break;
      }
    }
    return OpenApiDocument._(
      json,
      title: '${info['title'] ?? 'API sin título'}',
      version: '${info['version'] ?? ''}',
      specVersion: v3 ? 'OpenAPI $openapi' : 'Swagger 2.0',
      servers: servers,
      operations: operations,
      security: security,
    );
  }

  /// Path relative to the integration base URL, honouring the server prefix.
  String resourcePathFor(OpenApiOperation operation, String integrationBase) {
    if (servers.isEmpty) return operation.path;
    final server = Uri.tryParse(servers.first);
    final base = Uri.tryParse(integrationBase);
    if (server == null || base == null) return operation.path;
    String clean(String value) =>
        value.endsWith('/') ? value.substring(0, value.length - 1) : value;
    final serverPath = clean(server.path);
    final basePath = clean(base.path);
    if (serverPath.startsWith(basePath) &&
        serverPath.length > basePath.length) {
      return '${serverPath.substring(basePath.length)}${operation.path}';
    }
    return operation.path;
  }
}

Object? _plain(Object? value) => switch (value) {
  YamlMap map => {
    for (final entry in map.entries) '${entry.key}': _plain(entry.value),
  },
  YamlList list => [for (final item in list) _plain(item)],
  Map map => {
    for (final entry in map.entries) '${entry.key}': _plain(entry.value),
  },
  List list => [for (final item in list) _plain(item)],
  _ => value,
};

OpenApiSecurity _security(String name, Object? raw) {
  final scheme = raw is Map ? raw : const {};
  final type = '${scheme['type'] ?? ''}';
  final location = '${scheme['in'] ?? ''}';
  final httpScheme = '${scheme['scheme'] ?? ''}'.toLowerCase();
  if (type == 'apiKey') {
    final header = '${scheme['name'] ?? ''}';
    return location == 'header'
        ? OpenApiSecurity(
            name: name,
            label: 'API key en el encabezado $header',
            itoneType: 'api_key',
          )
        : OpenApiSecurity(
            name: name,
            label: 'API key en ${location == 'query' ? 'la URL' : location}',
            reason: 'ITOne solo envía API keys en encabezados.',
          );
  }
  if (type == 'basic' || (type == 'http' && httpScheme == 'basic')) {
    return OpenApiSecurity(
      name: name,
      label: 'Usuario y contraseña (Basic)',
      itoneType: 'basic',
    );
  }
  if (type == 'http' && httpScheme == 'bearer') {
    return OpenApiSecurity(
      name: name,
      label: 'Token Bearer',
      itoneType: 'bearer_token',
    );
  }
  return OpenApiSecurity(
    name: name,
    label: switch (type) {
      'oauth2' => 'OAuth 2.0',
      'openIdConnect' => 'OpenID Connect',
      'mutualTLS' => 'Certificado de cliente (mTLS)',
      'http' => 'HTTP $httpScheme',
      _ => type.isEmpty ? 'Desconocida' : type,
    },
    reason: 'ITOne aún no soporta este tipo de autenticación.',
  );
}

class _Reader {
  _Reader(this.root);
  final Map<String, dynamic> root;

  Object? resolve(Object? value, [int depth = 0]) {
    if (depth > 12) return const <String, dynamic>{};
    if (value is Map && value[r'$ref'] is String) {
      final ref = value[r'$ref'] as String;
      if (!ref.startsWith('#/')) return const <String, dynamic>{};
      Object? current = root;
      for (final raw in ref.substring(2).split('/')) {
        final part = raw.replaceAll('~1', '/').replaceAll('~0', '~');
        if (current is! Map || !current.containsKey(part)) {
          return const <String, dynamic>{};
        }
        current = current[part];
      }
      return resolve(current, depth + 1);
    }
    return value;
  }

  Map schema(Object? raw, [int depth = 0]) {
    final value = resolve(raw, depth);
    if (value is! Map) return const {};
    if (depth > 12) return value;
    if (value['allOf'] is List) {
      final properties = <String, dynamic>{};
      final required = <dynamic>[];
      for (final part in value['allOf'] as List) {
        final resolved = schema(part, depth + 1);
        if (resolved['properties'] is Map) {
          properties.addAll(Map<String, dynamic>.from(resolved['properties']));
        }
        if (resolved['required'] is List) required.addAll(resolved['required']);
      }
      return {
        ...value,
        'type': 'object',
        'properties': properties,
        'required': required,
      };
    }
    for (final key in ['oneOf', 'anyOf']) {
      if (value[key] is List && (value[key] as List).isNotEmpty) {
        return schema((value[key] as List).first, depth + 1);
      }
    }
    return value;
  }

  String typeOf(Map schema) {
    var type = schema['type'];
    if (type is List) {
      type = type.firstWhere((t) => t != 'null', orElse: () => 'string');
    }
    if (type is String) return type;
    if (schema['properties'] is Map) return 'object';
    if (schema['items'] != null) return 'array';
    return 'string';
  }

  String _example(Map schema) {
    final value = schema['example'] ?? schema['default'];
    if (value == null) return '';
    return value is String ? value : jsonEncode(value);
  }

  OpenApiParameter parameter(Map raw) {
    final schemaValue = raw['schema'] != null ? schema(raw['schema']) : raw;
    final type = typeOf(schemaValue);
    final format = schemaValue['format'];
    return OpenApiParameter(
      name: '${raw['name'] ?? ''}',
      location: '${raw['in'] ?? ''}',
      type: type,
      required: raw['required'] == true,
      description: [
        if (raw['description'] is String) raw['description'] as String,
        if (format is String) 'Formato: $format',
        if (schemaValue['enum'] is List)
          'Valores: ${(schemaValue['enum'] as List).join(', ')}',
      ].join(' · '),
      example: raw['example'] is String ? raw['example'] as String : null,
    );
  }

  List<OpenApiParameter> objectFields(Map value) {
    final required = value['required'] is List
        ? (value['required'] as List).map((e) => '$e').toSet()
        : <String>{};
    final properties = value['properties'] is Map
        ? value['properties'] as Map
        : const {};
    return [
      for (final entry in properties.entries)
        () {
          final field = schema(entry.value);
          final example = _example(field);
          return OpenApiParameter(
            name: '${entry.key}',
            location: 'body',
            type: typeOf(field),
            required: required.contains('${entry.key}'),
            description: [
              if (field['description'] is String)
                field['description'] as String,
              if (field['format'] is String) 'Formato: ${field['format']}',
              if (field['enum'] is List)
                'Valores: ${(field['enum'] as List).join(', ')}',
            ].join(' · '),
            example: example.isEmpty ? null : example,
          );
        }(),
    ];
  }

  List<ResponseField> responseFields(Object? raw) {
    final fields = <ResponseField>[];
    void walk(
      Object? node,
      String path,
      String label,
      int depth,
      String? parent,
    ) {
      if (fields.length >= 300) return;
      final value = schema(node);
      final type = typeOf(value);
      fields.add(
        ResponseField(
          path: path,
          label: label,
          depth: depth,
          type: switch (type) {
            'array' => 'lista',
            'object' => 'objeto',
            'integer' || 'number' => 'número',
            'boolean' => 'sí/no',
            _ => 'texto',
          },
          parent: parent,
          sample: _example(value).isEmpty ? null : _example(value),
          description: value['description'] is String
              ? value['description'] as String
              : '',
          selectable: isSafeApiPath(path),
          origin: FieldOrigin.documented,
        ),
      );
      if (depth >= 8) return;
      if (type == 'object' && value['properties'] is Map) {
        for (final entry in (value['properties'] as Map).entries) {
          walk(
            entry.value,
            '$path.${entry.key}',
            '${entry.key}',
            depth + 1,
            path,
          );
        }
      } else if (type == 'array' && value['items'] != null) {
        walk(value['items'], '$path.0', 'Elemento 1', depth + 1, path);
      }
    }

    if (raw != null) walk(raw, 'body', 'Respuesta', 0, null);
    return fields;
  }

  Map? _jsonContent(Object? content) {
    if (content is! Map || content.isEmpty) return null;
    for (final entry in content.entries) {
      final type = '${entry.key}'.toLowerCase();
      if (type.startsWith('application/json') ||
          type.contains('+json') ||
          type == '*/*') {
        return entry.value is Map ? entry.value as Map : const {};
      }
    }
    return null;
  }

  OpenApiOperation operation(
    String method,
    String path,
    Map raw,
    List shared,
    bool v3,
    Object? globalSecurity,
  ) {
    final parameters = <String, OpenApiParameter>{};
    for (final item in [
      ...shared,
      ...(raw['parameters'] is List ? raw['parameters'] as List : []),
    ]) {
      final resolved = resolve(item);
      if (resolved is! Map) continue;
      final parameter = this.parameter(resolved);
      parameters['${parameter.location}:${parameter.name}'] = parameter;
    }
    var bodyFields = <OpenApiParameter>[];
    var bodyNote = '';
    if (v3 && raw['requestBody'] != null) {
      final request = resolve(raw['requestBody']);
      final content = request is Map ? request['content'] : null;
      final json = _jsonContent(content);
      if (json == null && content is Map && content.isNotEmpty) {
        bodyNote =
            'Envía ${content.keys.join(', ')}; ITOne solo envía cuerpos JSON.';
      } else if (json != null) {
        final body = schema(json['schema']);
        if (typeOf(body) == 'object') {
          bodyFields = objectFields(body);
        } else if (json['schema'] != null) {
          bodyNote = 'El cuerpo es una lista o un valor simple; configúralo en Avanzado.';
        }
      }
    }
    final bodyParameter = parameters.values
        .where((p) => p.location == 'body')
        .firstOrNull;
    if (!v3 && bodyParameter != null) {
      parameters.removeWhere((_, p) => p.location == 'body');
      final rawBody = [...shared, ...(raw['parameters'] as List? ?? [])]
          .map(resolve)
          .whereType<Map>()
          .where((p) => p['in'] == 'body')
          .firstOrNull;
      final body = schema(rawBody?['schema']);
      if (typeOf(body) == 'object') {
        bodyFields = objectFields(body);
      } else {
        bodyNote = 'El cuerpo es una lista o un valor simple; configúralo en Avanzado.';
      }
    }
    final responses = raw['responses'] is Map
        ? raw['responses'] as Map
        : const {};
    final codes = responses.keys.map((k) => '$k').toList();
    final code =
        ['200', '201', '202', '2XX'].where(codes.contains).firstOrNull ??
        codes.where((c) => c.startsWith('2')).firstOrNull ??
        (codes.contains('default') ? 'default' : null);
    Object? responseSchema;
    if (code != null) {
      final response = resolve(responses[code]);
      if (response is Map) {
        responseSchema = v3
            ? (_jsonContent(response['content']) ?? const {})['schema']
            : response['schema'];
      }
    }
    final securityList = raw['security'] ?? globalSecurity;
    return OpenApiOperation(
      method: method,
      path: path,
      operationId: '${raw['operationId'] ?? ''}',
      summary: '${raw['summary'] ?? ''}'.trim(),
      description: '${raw['description'] ?? ''}'.trim(),
      deprecated: raw['deprecated'] == true,
      parameters: parameters.values.toList(),
      bodyFields: bodyFields,
      bodyNote: bodyNote,
      responseFields: responseFields(responseSchema),
      security: [
        if (securityList is List)
          for (final requirement in securityList)
            if (requirement is Map) ...requirement.keys.map((k) => '$k'),
      ],
    );
  }
}
