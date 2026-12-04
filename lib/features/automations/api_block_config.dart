import 'dart:convert';

final apiVariablePattern = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,39}$');
final apiPathPattern = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)*$');
final apiPlaceholder = RegExp(r'\{\{([a-zA-Z][a-zA-Z0-9_.]*)\}\}');
const _blockedKeys = {'__proto__', 'prototype', 'constructor'};
const maxApiOutputs = 20;

bool isSafeApiPath(String path) =>
    apiPathPattern.hasMatch(path) &&
    !path.split('.').any(_blockedKeys.contains);

/// Variables saved from the API response: variable name → path on the full
/// result (`{ok, status_code, body}`), e.g. `paciente_nombres → body.0.nombres`.
Map<String, String> parseOutputMap(String? raw) {
  if (raw == null || raw.trim().isEmpty) return {};
  Object? value;
  try {
    value = jsonDecode(raw);
  } on FormatException {
    throw const FormatException('Los datos que se guardan no son JSON válido.');
  }
  if (value is! Map) {
    throw const FormatException(
      'Los datos que se guardan deben ser un objeto JSON.',
    );
  }
  if (value.length > maxApiOutputs) {
    throw const FormatException('Guarda como máximo 20 datos por bloque API.');
  }
  final result = <String, String>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is! String || !apiVariablePattern.hasMatch(key)) {
      throw FormatException(
        'Nombre de variable no válido: $key. Usa letras, números y _ (máx. 40).',
      );
    }
    final path = entry.value;
    if (path is! String || !isSafeApiPath(path)) {
      throw FormatException('Campo de respuesta no válido para $key.');
    }
    result[key] = path;
  }
  return result;
}

/// Mirrors the bot engine: absent fields, empty lists and nulls become ''.
Object? optionalValueAt(Object? value, String path) {
  for (final part in path.split('.')) {
    if (_blockedKeys.contains(part)) return '';
    if (value is Map && value.containsKey(part)) {
      value = value[part];
    } else if (value is List &&
        RegExp(r'^(0|[1-9][0-9]*)$').hasMatch(part) &&
        int.parse(part) < value.length) {
      value = value[int.parse(part)];
    } else {
      return '';
    }
  }
  return value ?? '';
}

/// Derived result of an API block, as in the engine: 'si' when the list at
/// [path] holds exactly one record, 'no' when it is empty, null otherwise
/// (several records or unexpected format, which continue by Error).
String? apiMatchOutcome(Object? result, String path) {
  final list = optionalValueAt(result, path.isEmpty ? 'body' : path);
  if (list is! List) return null;
  if (list.isEmpty) return 'no';
  return list.length == 1 && list.single is Map ? 'si' : null;
}

/// Validates match_variable/match_path; returns null when valid or disabled.
String? apiMatchError(Map<String, String> config) {
  final variable = (config['match_variable'] ?? '').trim();
  if (variable.isEmpty) return null;
  final path = (config['match_path'] ?? '').trim();
  if (!apiVariablePattern.hasMatch(variable)) {
    return 'el nombre del resultado «encontrado» no es válido.';
  }
  if (path.isNotEmpty && !isSafeApiPath(path)) {
    return 'la lista del resultado «encontrado» no es válida.';
  }
  final result = (config['result_variable'] ?? '').trim();
  Map<String, String> outputs;
  try {
    outputs = parseOutputMap(config['output_map']);
  } on FormatException {
    outputs = {};
  }
  if (variable == (result.isEmpty ? 'api_result' : result) ||
      outputs.containsKey(variable)) {
    return '«$variable» ya se usa para otro dato de la API.';
  }
  return null;
}

Set<String> templateVariables(Object? value) => switch (value) {
  String text => {for (final m in apiPlaceholder.allMatches(text)) m[1]!},
  Map map => {for (final child in map.values) ...templateVariables(child)},
  List list => {for (final child in list) ...templateVariables(child)},
  _ => {},
};

Set<String> rawTemplateVariables(String raw) {
  try {
    return templateVariables(jsonDecode(raw.trim().isEmpty ? '{}' : raw));
  } on FormatException {
    return {};
  }
}

/// Replaces `{{variable}}` with test values, as the engine does at runtime.
Object? renderTestValue(Object? value, Map<String, String> samples) =>
    switch (value) {
      String text => text.replaceAllMapped(apiPlaceholder, (m) {
        final sample = samples[m[1]!];
        if (sample == null || sample.isEmpty) {
          throw FormatException('Escribe un valor de prueba para ${m[1]}.');
        }
        return sample;
      }),
      Map map => {
        for (final entry in map.entries)
          entry.key: renderTestValue(entry.value, samples),
      },
      List list => [for (final item in list) renderTestValue(item, samples)],
      _ => value,
    };

enum ApiValueMode { variable, fixed, combined }

class ApiField {
  ApiField({
    this.name = '',
    this.mode = ApiValueMode.variable,
    this.value = '',
    this.type = 'string',
    this.required = false,
    this.description = '',
    this.documented = false,
  });
  String name;
  ApiValueMode mode;
  String value;
  String type;
  bool required;
  String description;
  bool documented;

  static ApiField fromJson(String name, Object? raw) {
    if (raw is bool) {
      return ApiField(
        name: name,
        mode: ApiValueMode.fixed,
        value: '$raw',
        type: 'boolean',
      );
    }
    if (raw is num) {
      return ApiField(
        name: name,
        mode: ApiValueMode.fixed,
        value: '$raw',
        type: raw is int ? 'integer' : 'number',
      );
    }
    if (raw is! String) {
      throw const FormatException(
        'Contiene listas, objetos o valores nulos. Edítalo en Avanzado.',
      );
    }
    final matches = apiPlaceholder.allMatches(raw).toList();
    if (matches.length == 1 && matches.single[0] == raw) {
      return ApiField(name: name, value: matches.single[1]!);
    }
    return ApiField(
      name: name,
      mode: matches.isEmpty ? ApiValueMode.fixed : ApiValueMode.combined,
      value: raw,
    );
  }

  Object? toJson() {
    switch (mode) {
      case ApiValueMode.variable:
        return '{{$value}}';
      case ApiValueMode.combined:
        return value;
      case ApiValueMode.fixed:
        final text = value.trim();
        if (type == 'integer') return int.tryParse(text) ?? value;
        if (type == 'number') return num.tryParse(text) ?? value;
        if (type == 'boolean' && (text == 'true' || text == 'false')) {
          return text == 'true';
        }
        return value;
    }
  }
}

/// Parses a flat JSON object into editable rows; throws when it needs Avanzado.
List<ApiField> parseApiFields(String raw) {
  Object? value;
  try {
    value = jsonDecode(raw.trim().isEmpty ? '{}' : raw);
  } on FormatException {
    throw const FormatException('El JSON no es válido.');
  }
  if (value is! Map) {
    throw const FormatException('Debe ser un objeto JSON, por ejemplo {}.');
  }
  return [
    for (final entry in value.entries)
      ApiField.fromJson(entry.key as String, entry.value),
  ];
}

String encodeApiFields(List<ApiField> fields) {
  final result = <String, Object?>{};
  for (final field in fields) {
    final name = field.name.trim();
    if (name.isEmpty) {
      throw const FormatException('Cada dato enviado necesita un nombre.');
    }
    if (name.length > 100) {
      throw FormatException('El nombre "$name" supera 100 caracteres.');
    }
    if (result.containsKey(name)) {
      throw FormatException('El dato "$name" está repetido.');
    }
    if (field.mode == ApiValueMode.variable && field.value.isEmpty) {
      throw FormatException('Elige la variable que se envía en "$name".');
    }
    if (field.mode == ApiValueMode.fixed &&
        apiPlaceholder.hasMatch(field.value)) {
      throw FormatException(
        '"$name" contiene una variable; usa el modo Texto con variables.',
      );
    }
    result[name] = field.toJson();
  }
  return jsonEncode(result);
}

enum FieldOrigin { observed, documented, both }

class ResponseField {
  ResponseField({
    required this.path,
    required this.label,
    required this.depth,
    required this.type,
    this.parent,
    this.sample,
    this.length,
    this.description = '',
    this.selectable = true,
    this.origin = FieldOrigin.observed,
  });
  final String path;
  final String label;
  final int depth;
  String type;
  final String? parent;
  String? sample;
  int? length;
  String description;
  bool selectable;
  FieldOrigin origin;
  bool get container => type == 'lista' || type == 'objeto';
  String get key => path.split('.').last;
}

String _typeOf(Object? value) => switch (value) {
  null => 'nulo',
  String _ => 'texto',
  bool _ => 'sí/no',
  num _ => 'número',
  List _ => 'lista',
  Map _ => 'objeto',
  _ => 'desconocido',
};

String _sample(Object? value) {
  final text = switch (value) {
    null => 'null',
    String s => s,
    List l => '${l.length} elemento${l.length == 1 ? '' : 's'}',
    Map m => '${m.length} campo${m.length == 1 ? '' : 's'}',
    _ => '$value',
  };
  return text.length > 80 ? '${text.substring(0, 80)}…' : text;
}

/// Fields observed in a real response body, rooted at `body`.
List<ResponseField> observedResponseFields(Object? body) {
  final fields = <ResponseField>[];
  void walk(
    Object? value,
    String path,
    String label,
    int depth,
    String? parent,
    bool selectable,
  ) {
    if (fields.length >= 400) return;
    fields.add(
      ResponseField(
        path: path,
        label: label,
        depth: depth,
        type: _typeOf(value),
        parent: parent,
        sample: _sample(value),
        length: value is List ? value.length : null,
        selectable: selectable,
      ),
    );
    if (depth >= 8) return;
    if (value is Map) {
      for (final entry in value.entries) {
        final key = '${entry.key}';
        walk(
          entry.value,
          '$path.$key',
          key,
          depth + 1,
          path,
          selectable &&
              RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(key) &&
              !_blockedKeys.contains(key),
        );
      }
    } else if (value is List) {
      for (var i = 0; i < value.length && i < 3; i++) {
        walk(
          value[i],
          '$path.$i',
          'Elemento ${i + 1}',
          depth + 1,
          path,
          selectable,
        );
      }
    }
  }

  walk(body, 'body', 'Respuesta', 0, null, true);
  return fields;
}

/// Merges observed fields with documented ones, keeping tree order.
List<ResponseField> mergeResponseFields(
  List<ResponseField> observed,
  List<ResponseField> documented,
) {
  final byPath = <String, ResponseField>{};
  final children = <String?, List<String>>{};
  void add(ResponseField field) {
    final existing = byPath[field.path];
    if (existing == null) {
      byPath[field.path] = field;
      children.putIfAbsent(field.parent, () => []).add(field.path);
      return;
    }
    if (existing.origin != field.origin) existing.origin = FieldOrigin.both;
    if (existing.type == 'nulo' && field.origin == FieldOrigin.documented) {
      existing.description = [
        'Llegó nulo en la prueba; documentado como ${field.type}.',
        if (field.description.isNotEmpty) field.description,
      ].join(' ');
    } else if (existing.description.isEmpty) {
      existing.description = field.description;
    }
  }

  for (final field in observed) {
    add(field);
  }
  for (final field in documented) {
    add(field);
  }
  final ordered = <ResponseField>[];
  void visit(String? parent) {
    for (final path in children[parent] ?? const <String>[]) {
      ordered.add(byPath[path]!);
      visit(path);
    }
  }

  visit(null);
  return ordered;
}

String suggestVariableName(String path, String resultVariable) {
  final key = path
      .split('.')
      .lastWhere(
        (part) => int.tryParse(part) == null && part != 'body',
        orElse: () => 'dato',
      )
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_]'), '_');
  final prefix = resultVariable.isEmpty || resultVariable == 'api_result'
      ? ''
      : '${resultVariable}_';
  var name = '$prefix$key';
  if (!RegExp(r'^[a-zA-Z]').hasMatch(name)) name = 'dato_$name';
  return name.length > 40 ? name.substring(0, 40) : name;
}
