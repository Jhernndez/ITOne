import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_block_config.dart';
import 'flow_backup_files.dart';
import 'flow_repository.dart';
import 'openapi_document.dart';

const _accent = Color(0xFF1264D8);
const _apiColor = Color(0xFF159DB5);
const _muted = Color(0xFF5B6B7F);

const patientPathLabels = {
  'patient_name_path': 'Nombre del paciente',
  'patient_document_path': 'Documento',
  'patient_eps_path': 'EPS',
  'patient_coverage_path': 'Tipo de atención',
  'patient_last_appointment_path': 'Fecha / horario de última cita',
  'patient_appointment_status_path': 'Estado de cita devuelto por la API',
  'patient_professional_path': 'Profesional',
};

Map<String, dynamic>? _jsonObject(String? raw) {
  try {
    final value = jsonDecode(raw == null || raw.trim().isEmpty ? '{}' : raw);
    return value is Map<String, dynamic> ? value : null;
  } on FormatException {
    return null;
  }
}

/// Readable one-line description shown on the canvas and in the inspector.
String apiBlockSummary(
  Map<String, String> config,
  List<Map<String, dynamic>> resources,
) {
  final id = config['resource_id'] ?? '';
  if (id.isEmpty) return 'Sin operación configurada';
  final resource = resources.where((r) => r['id'] == id).firstOrNull;
  if (resource == null) return 'Recurso no disponible: elige otra operación';
  final method = '${resource['http_method']}';
  final sent = [
    ...?_jsonObject(config['query'])?.keys,
    if (method != 'GET') ...?_jsonObject(config['body'])?.keys,
  ];
  Map<String, String> saved;
  try {
    saved = parseOutputMap(config['output_map']);
  } on FormatException {
    saved = {};
  }
  return [
    '$method ${resource['path'] ?? ''}',
    if (sent.isNotEmpty) 'Envía: ${sent.join(', ')}',
    if (saved.isNotEmpty) 'Guarda: ${saved.keys.join(', ')}',
    if ((config['match_variable'] ?? '').trim().isNotEmpty)
      'Indica: ${config['match_variable']!.trim()} (si/no)',
  ].join(' · ');
}

Widget variableTag(String name) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
  decoration: BoxDecoration(
    color: const Color(0xFFE8F1FD),
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: const Color(0xFFB9D3F7)),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.data_object, size: 14, color: _accent),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          name,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _accent,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    ],
  ),
);

Widget _tag(String text, Color color) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
  decoration: BoxDecoration(
    color: color.withValues(alpha: .12),
    borderRadius: BorderRadius.circular(8),
  ),
  child: Text(
    text,
    style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
  ),
);

Widget methodTag(String method) => _tag(method, switch (method) {
  'GET' => const Color(0xFF218C4E),
  'POST' => _accent,
  'DELETE' => const Color(0xFFC62828),
  _ => const Color(0xFFB26A00),
});

Widget _notice(String text, {bool error = false, bool warning = false}) {
  final color = error
      ? const Color(0xFFC62828)
      : warning
      ? const Color(0xFF9A6200)
      : _accent;
  return Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withValues(alpha: .25)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          error
              ? Icons.error_outline
              : warning
              ? Icons.warning_amber
              : Icons.info_outline,
          size: 18,
          color: color,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(color: color)),
        ),
      ],
    ),
  );
}

String _failure(Object error) => error is PostgrestException
    ? error.code == '23505'
          ? 'Ya existe un recurso con ese nombre en la integración. '
                'Habilítalo para automatización en Integraciones.'
          : error.message
    : error is FunctionException && error.details is Map
    ? '${(error.details as Map)['error'] ?? 'La función no respondió correctamente.'}'
    : error is FormatException
    ? error.message
    : '$error';

class _Output {
  _Output(String name, this.path) : name = TextEditingController(text: name);
  final TextEditingController name;
  final String path;
}

/// Wide dialog to configure an "Ejecutar API" block without writing JSON.
/// Returns the full block configuration, or null when cancelled.
class ApiBlockEditor extends StatefulWidget {
  const ApiBlockEditor({
    super.key,
    required this.tenantId,
    required this.repository,
    required this.files,
    required this.config,
    required this.variables,
    required this.outputs,
    required this.enabled,
  });
  final String tenantId;
  final FlowRepository repository;
  final FlowBackupFiles files;
  final Map<String, String> config;
  final List<String> variables;
  final List<({String port, String? target})> outputs;
  final bool enabled;

  @override
  State<ApiBlockEditor> createState() => _ApiBlockEditorState();
}

class _ApiBlockEditorState extends State<ApiBlockEditor> {
  late final _title = TextEditingController(text: widget.config['title'] ?? '');
  late final _query = TextEditingController(text: widget.config['query'] ?? '');
  late final _body = TextEditingController(text: widget.config['body'] ?? '');
  late final _outputMap = TextEditingController(
    text: widget.config['output_map'] ?? '',
  );
  late final _resultVariable = TextEditingController(
    text: widget.config['result_variable'] ?? '',
  );
  late final _resultPath = TextEditingController(
    text: widget.config['result_path'] ?? '',
  );
  late final _simulation = TextEditingController(
    text: widget.config['simulation_response'] ?? '',
  );
  late bool _match = (widget.config['match_variable'] ?? '').trim().isNotEmpty;
  late final _matchVariable = TextEditingController(
    text: (widget.config['match_variable'] ?? '').trim().isEmpty
        ? 'paciente_encontrado'
        : widget.config['match_variable']!.trim(),
  );
  late String _matchPath = (widget.config['match_path'] ?? '').trim().isEmpty
      ? 'body'
      : widget.config['match_path']!.trim();
  final _url = TextEditingController();
  final _search = TextEditingController();
  late final Map<String, String> _patient = {
    for (final key in patientPathLabels.keys) key: widget.config[key] ?? '',
  };
  late String _status = widget.config['patient_appointment_status'] ?? '';
  late String _resourceId = widget.config['resource_id'] ?? '';
  String? _integrationId;
  List<Map<String, dynamic>> _resources = [];
  List<Map<String, dynamic>> _integrations = [];
  bool _loading = true;
  String? _loadError;

  List<ApiField> _queryRows = [];
  List<ApiField> _bodyRows = [];
  String? _queryLock;
  String? _bodyLock;
  String? _rowsError;
  final Map<ApiField, TextEditingController> _names = {};
  final Map<ApiField, TextEditingController> _values = {};

  List<_Output> _outputs = [];
  String? _outputsLock;

  OpenApiDocument? _document;
  String _documentSource = '';
  String? _documentNotice;
  String? _documentError;
  bool _documentBusy = false;
  bool _showImport = false;
  OpenApiOperation? _operation;

  final Map<String, TextEditingController> _samples = {};
  Map<String, dynamic>? _result;
  String? _testError;
  bool _uncertain = false;
  bool _testing = false;
  List<ResponseField> _fields = [];
  String? _saveError;

  bool get _editable => widget.enabled && !_testing && !_documentBusy;
  Map<String, dynamic>? get _resource =>
      _resources.where((r) => r['id'] == _resourceId).firstOrNull;
  String get _method =>
      '${_resource?['http_method'] ?? _operation?.method ?? 'GET'}';
  Map<String, dynamic>? get _integration =>
      _integrations.where((i) => i['id'] == _integrationId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _parseRows(false);
    _parseRows(true);
    _parseOutputs();
    _load();
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _query,
      _body,
      _outputMap,
      _resultVariable,
      _resultPath,
      _simulation,
      _matchVariable,
      _url,
      _search,
      ..._names.values,
      ..._values.values,
      ..._samples.values,
      for (final output in _outputs) output.name,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final resources = await widget.repository.apiResources(widget.tenantId);
      var integrations = <Map<String, dynamic>>[];
      try {
        integrations = await widget.repository.apiIntegrations(widget.tenantId);
      } catch (_) {
        // Members without access still see the integrations of their resources.
      }
      for (final resource in resources) {
        final joined = resource['tenant_api_integrations'];
        if (joined is Map &&
            !integrations.any((i) => i['id'] == joined['id'])) {
          integrations.add(Map<String, dynamic>.from(joined));
        }
      }
      if (!mounted) return;
      setState(() {
        _resources = resources;
        _integrations = integrations;
        _integrationId =
            _resource?['integration_id'] as String? ??
            (integrations.length == 1 ? integrations.single['id'] : null)
                as String?;
        _loading = false;
      });
      await _loadDocument();
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = _failure(error);
        });
      }
    }
  }

  Future<void> _loadDocument() async {
    final integration = _integrationId;
    if (integration == null) return;
    try {
      final row = await widget.repository.apiDocument(
        widget.tenantId,
        integration,
      );
      if (!mounted || row == null || integration != _integrationId) return;
      setState(() {
        _document = OpenApiDocument.fromJson(
          Map<String, dynamic>.from(row['document'] as Map),
        );
        _documentSource = '${row['source'] ?? ''}';
        _operation = _matchingOperation();
        _refreshFields();
      });
    } catch (_) {
      // Documentation is optional; manual configuration keeps working.
    }
  }

  String _resourcePath(OpenApiOperation op) =>
      _document!.resourcePathFor(op, '${_integration?['base_url'] ?? ''}');

  OpenApiOperation? _matchingOperation() {
    final resource = _resource;
    if (_document == null || resource == null) return null;
    return _document!.operations
        .where(
          (op) =>
              op.method == resource['http_method'] &&
              _resourcePath(op) == resource['path'],
        )
        .firstOrNull;
  }

  Map<String, dynamic>? _matchingResource(OpenApiOperation op) => _resources
      .where(
        (r) =>
            r['integration_id'] == _integrationId &&
            r['http_method'] == op.method &&
            r['path'] == _resourcePath(op),
      )
      .firstOrNull;

  // ---- Rows <-> JSON -------------------------------------------------------

  TextEditingController _controller(
    Map<ApiField, TextEditingController> store,
    ApiField field,
    String text,
  ) => store.putIfAbsent(field, () => TextEditingController(text: text));

  void _forget(ApiField field) {
    _names.remove(field)?.dispose();
    _values.remove(field)?.dispose();
  }

  void _parseRows(bool body) {
    final raw = (body ? _body : _query).text;
    try {
      final rows = parseApiFields(raw);
      for (final old in body ? _bodyRows : _queryRows) {
        _forget(old);
      }
      if (body) {
        _bodyRows = rows;
        _bodyLock = null;
      } else {
        _queryRows = rows;
        _queryLock = null;
      }
    } on FormatException catch (error) {
      if (body) {
        _bodyLock = error.message;
      } else {
        _queryLock = error.message;
      }
    }
  }

  void _encodeRows(bool body) {
    try {
      final text = encodeApiFields(body ? _bodyRows : _queryRows);
      (body ? _body : _query).text = text == '{}' ? '' : text;
      _rowsError = null;
    } on FormatException catch (error) {
      _rowsError = error.message;
    }
  }

  void _parseOutputs() {
    try {
      final map = parseOutputMap(_outputMap.text);
      for (final output in _outputs) {
        output.name.dispose();
      }
      _outputs = [for (final e in map.entries) _Output(e.key, e.value)];
      _outputsLock = null;
    } on FormatException catch (error) {
      _outputsLock = error.message;
    }
  }

  void _encodeOutputs() {
    _outputMap.text = _outputs.isEmpty
        ? ''
        : jsonEncode({for (final o in _outputs) o.name.text.trim(): o.path});
  }

  void _refreshFields() {
    _fields = mergeResponseFields(
      _result == null ? [] : observedResponseFields(_result!['body']),
      _operation?.responseFields ?? [],
    );
  }

  // ---- OpenAPI -------------------------------------------------------------

  Future<void> _useDocument(String text, String source) async {
    final document = OpenApiDocument.parse(text);
    setState(() {
      _document = document;
      _documentSource = source;
      _operation = _matchingOperation();
      _showImport = false;
      _documentNotice = null;
      _refreshFields();
    });
    final integration = _integrationId;
    if (integration == null) return;
    try {
      await widget.repository.saveApiDocument(
        widget.tenantId,
        integration,
        source,
        document.json,
      );
    } catch (error) {
      if (mounted) {
        setState(
          () => _documentNotice =
              'La documentación se usará solo mientras esté abierta esta ventana: '
              'no se pudo guardar (${_failure(error)}).',
        );
      }
    }
  }

  Future<void> _importDocument({required bool fromUrl}) async {
    setState(() {
      _documentBusy = true;
      _documentError = null;
    });
    try {
      if (fromUrl) {
        final url = _url.text.trim();
        if (url.isEmpty) {
          throw const FormatException('Escribe la URL de la documentación.');
        }
        await _useDocument(
          await widget.repository.fetchOpenApi(widget.tenantId, url),
          url,
        );
      } else {
        final file = await widget.files.openApiDocument();
        if (file != null) await _useDocument(file.text, file.name);
      }
    } catch (error) {
      if (mounted) setState(() => _documentError = _failure(error));
    } finally {
      if (mounted) setState(() => _documentBusy = false);
    }
  }

  void _addDocumented(List<ApiField> rows, OpenApiParameter parameter) {
    if (rows.any((row) => row.name == parameter.name)) return;
    final variable = widget.variables.contains(parameter.name);
    rows.add(
      ApiField(
        name: parameter.name,
        mode: variable ? ApiValueMode.variable : ApiValueMode.fixed,
        value: variable ? parameter.name : parameter.example ?? '',
        type: parameter.type,
        required: parameter.required,
        description: parameter.description,
        documented: true,
      ),
    );
  }

  void _describe(List<ApiField> rows, List<OpenApiParameter> documented) {
    for (final row in rows) {
      final match = documented.where((p) => p.name == row.name).firstOrNull;
      if (match == null) continue;
      row
        ..documented = true
        ..required = match.required
        ..description = match.description
        ..type = row.mode == ApiValueMode.fixed ? row.type : match.type;
    }
  }

  void _selectOperation(OpenApiOperation op) {
    setState(() {
      _operation = op;
      final match = _matchingResource(op);
      if (match != null) _resourceId = match['id'] as String;
      if (_queryLock == null) {
        _describe(_queryRows, op.query);
        for (final p in op.query.where((p) => p.required)) {
          _addDocumented(_queryRows, p);
        }
        _encodeRows(false);
      }
      if (_bodyLock == null && op.method != 'GET') {
        _describe(_bodyRows, op.bodyFields);
        for (final p in op.bodyFields.where((p) => p.required && p.simple)) {
          _addDocumented(_bodyRows, p);
        }
        _encodeRows(true);
      }
      final title = _title.text.trim();
      if (title.isEmpty || title == 'Ejecutar API') _title.text = op.title;
      _refreshFields();
    });
  }

  Future<void> _createResource() async {
    final op = _operation;
    final integration = _integrationId;
    if (op == null || integration == null) return;
    setState(() => _documentBusy = true);
    try {
      final title = op.title.length > 80 ? op.title.substring(0, 80) : op.title;
      await widget.repository.createApiResource(
        widget.tenantId,
        integration,
        name: title,
        method: op.method,
        path: _resourcePath(op),
      );
      final resources = await widget.repository.apiResources(widget.tenantId);
      if (!mounted) return;
      setState(() {
        _resources = resources;
        _resourceId = _matchingResource(op)?['id'] as String? ?? _resourceId;
        _documentError = null;
      });
    } catch (error) {
      if (mounted) setState(() => _documentError = _failure(error));
    } finally {
      if (mounted) setState(() => _documentBusy = false);
    }
  }

  // ---- Test ----------------------------------------------------------------

  Set<String> get _testVariables => {
    ...rawTemplateVariables(_query.text),
    if (_method != 'GET') ...rawTemplateVariables(_body.text),
  };

  Future<void> _runTest() async {
    final resource = _resource;
    setState(() {
      _testError = null;
      _uncertain = false;
    });
    if (resource == null) {
      setState(() => _testError = 'Selecciona o crea primero la operación.');
      return;
    }
    Map<String, dynamic> query;
    Map<String, dynamic>? body;
    try {
      final samples = {
        for (final entry in _samples.entries) entry.key: entry.value.text,
      };
      final rawQuery = _jsonObject(_query.text);
      final rawBody = _jsonObject(_body.text);
      if (rawQuery == null || rawBody == null) {
        throw const FormatException(
          'Corrige el JSON en Avanzado antes de probar.',
        );
      }
      query = Map<String, dynamic>.from(
        renderTestValue(rawQuery, samples) as Map,
      );
      if (_method != 'GET') {
        body = Map<String, dynamic>.from(
          renderTestValue(rawBody, samples) as Map,
        );
      }
    } on FormatException catch (error) {
      setState(() => _testError = error.message);
      return;
    }
    if (_method != 'GET') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirmar prueba'),
          content: Text(
            '$_method puede crear, modificar o eliminar datos reales en el '
            'sistema externo. ¿Ejecutar la prueba?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Ejecutar prueba'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _testing = true);
    try {
      final result = await widget.repository.executeApiResource(
        widget.tenantId,
        resource['id'] as String,
        query: query,
        body: body,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _refreshFields();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _result = null;
        _refreshFields();
        _testError = _failure(error);
        _uncertain =
            error is FunctionException &&
            error.details is Map &&
            (error.details as Map)['outcome'] == 'unknown';
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  // ---- Outputs -------------------------------------------------------------

  void _addOutput(ResponseField field) {
    if (_outputs.length >= maxApiOutputs) {
      setState(() => _saveError = 'Guarda como máximo 20 datos por bloque.');
      return;
    }
    final base = suggestVariableName(field.path, _resultVariable.text.trim());
    final taken = {
      ...widget.variables,
      for (final o in _outputs) o.name.text.trim(),
      _resultVariable.text.trim().isEmpty
          ? 'api_result'
          : _resultVariable.text.trim(),
    };
    var name = base;
    for (var i = 2; taken.contains(name); i++) {
      final suffix = '_$i';
      name =
          '${base.length + suffix.length > 40 ? base.substring(0, 40 - suffix.length) : base}$suffix';
    }
    setState(() {
      _outputs.add(_Output(name, field.path));
      _encodeOutputs();
      _saveError = null;
    });
  }

  // ---- Save ----------------------------------------------------------------

  void _save() {
    try {
      if (_rowsError != null) throw FormatException(_rowsError!);
      for (final row in [
        if (_queryLock == null) ..._queryRows,
        if (_bodyLock == null && _method != 'GET') ..._bodyRows,
      ]) {
        if (row.required && row.value.trim().isEmpty) {
          throw FormatException(
            '«${row.name}» es obligatorio según la documentación: elige una '
            'variable o escribe un valor.',
          );
        }
      }
      for (final (label, raw) in [
        ('Parámetros de consulta', _query.text),
        ('Cuerpo de la solicitud', _body.text),
      ]) {
        if (_jsonObject(raw) == null) {
          throw FormatException('$label: debe ser un objeto JSON válido.');
        }
      }
      if (_outputsLock == null) {
        final names = <String>{};
        for (final output in _outputs) {
          final name = output.name.text.trim();
          if (!apiVariablePattern.hasMatch(name)) {
            throw FormatException(
              'Nombre de variable no válido para ${output.path}: usa letras, '
              'números y _ (máx. 40), empezando por una letra.',
            );
          }
          if (!names.add(name)) {
            throw FormatException('La variable $name está repetida.');
          }
        }
        _encodeOutputs();
      }
      final outputs = parseOutputMap(_outputMap.text);
      final result = _resultVariable.text.trim();
      if (result.isNotEmpty && !apiVariablePattern.hasMatch(result)) {
        throw const FormatException(
          'El nombre de la respuesta completa no es válido.',
        );
      }
      if (outputs.containsKey(result.isEmpty ? 'api_result' : result)) {
        throw const FormatException(
          'Un dato guardado usa el mismo nombre que la respuesta completa.',
        );
      }
      final path = _resultPath.text.trim();
      if (path.isNotEmpty && !isSafeApiPath(path)) {
        throw const FormatException('El campo de respuesta no es válido.');
      }
      if (_simulation.text.trim().isNotEmpty) {
        try {
          jsonDecode(_simulation.text);
        } on FormatException {
          throw const FormatException(
            'La respuesta ficticia no es JSON válido.',
          );
        }
      }
      final values = <String, String>{
        'title': _title.text.trim(),
        'resource_id': _resourceId,
        'query': _query.text.trim(),
        'body': _body.text.trim(),
        'result_variable': result,
        'result_path': path,
        'output_map': _outputMap.text.trim(),
        'simulation_response': _simulation.text.trim(),
        'match_variable': _match ? _matchVariable.text.trim() : '',
        'match_path': _match && _matchPath != 'body' ? _matchPath : '',
        ..._patient,
        'patient_appointment_status': _status,
      };
      final matchError = apiMatchError(values);
      if (matchError != null) {
        throw FormatException(
          '${matchError[0].toUpperCase()}${matchError.substring(1)}',
        );
      }
      for (final entry in values.entries) {
        if (entry.value.length > 1000) {
          throw FormatException(
            '${entry.key} supera 1000 caracteres; reduce los datos.',
          );
        }
      }
      Navigator.pop(context, values);
    } on FormatException catch (error) {
      setState(() => _saveError = error.message);
    }
  }

  // ---- UI ------------------------------------------------------------------

  Widget _section(
    int number,
    String title,
    String subtitle,
    List<Widget> children,
  ) => Card(
    key: ValueKey('api-section-$number'),
    margin: const EdgeInsets.only(bottom: 16),
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: Color(0xFFE1E6EE)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: _apiColor,
                child: Text(
                  '$number',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: .4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(color: _muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    ),
  );

  Widget _connection() => _section(
    1,
    'CONEXIÓN Y OPERACIÓN',
    'Qué sistema se consulta y qué operación se ejecuta.',
    [
      TextField(
        key: const ValueKey('api-title'),
        controller: _title,
        enabled: _editable,
        maxLength: 1000,
        decoration: const InputDecoration(
          labelText: 'Nombre del bloque',
          hintText: 'Ej.: Consultar paciente',
          border: OutlineInputBorder(),
        ),
      ),
      if (_loading) const LinearProgressIndicator(),
      if (_loadError != null)
        _notice(
          'No se pudieron cargar las integraciones: $_loadError',
          error: true,
        ),
      if (!_loading && _integrations.isEmpty)
        _notice(
          'No hay integraciones API. Créala en Configuración → Integraciones '
          'con la URL base y la credencial; luego vuelve aquí.',
          warning: true,
        ),
      if (_integrations.isNotEmpty) ...[
        const SizedBox(height: 4),
        DropdownButtonFormField<String>(
          key: ValueKey('api-integration-$_integrationId'),
          initialValue: _integrationId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Integración API',
            helperText: 'El sistema externo configurado en Integraciones.',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final integration in _integrations)
              DropdownMenuItem(
                value: integration['id'] as String,
                child: Text(
                  '${integration['name']} · ${Uri.tryParse('${integration['base_url']}')?.host ?? ''}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: !_editable
              ? null
              : (id) {
                  if (id == null || id == _integrationId) return;
                  setState(() {
                    _integrationId = id;
                    if (_resource?['integration_id'] != id) _resourceId = '';
                    _document = null;
                    _operation = null;
                    _documentNotice = null;
                    _refreshFields();
                  });
                  _loadDocument();
                },
        ),
        const SizedBox(height: 16),
        _resourcePicker(),
        const SizedBox(height: 16),
        _documentation(),
      ],
    ],
  );

  Widget _resourcePicker() {
    final options = _resources
        .where((r) => r['integration_id'] == _integrationId)
        .toList();
    final resource = _resource;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('api-resource-$_resourceId-${options.length}'),
          initialValue: resource == null ? null : _resourceId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Operación (recurso)',
            helperText: 'Ej.: Consultar paciente — GET /pacientes',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final r in options)
              DropdownMenuItem(
                value: r['id'] as String,
                child: Text(
                  '${r['name']} — ${r['http_method']} ${r['path'] ?? ''}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: !_editable
              ? null
              : (id) => setState(() {
                  _resourceId = id ?? '';
                  _operation = _matchingOperation();
                  _result = null;
                  _refreshFields();
                }),
        ),
        if (_resourceId.isNotEmpty && resource == null && !_loading)
          _notice(
            'La operación guardada ya no existe o no está habilitada para '
            'automatización. Elige otra o créala desde la documentación.',
            error: true,
          ),
        if (!_loading && options.isEmpty && _integrationId != null)
          _notice(
            'Esta integración no tiene operaciones habilitadas para '
            'automatización. Impórtalas desde la documentación OpenAPI o '
            'habilítalas en Integraciones.',
            warning: true,
          ),
        if (resource != null &&
            resource['http_method'] != 'GET' &&
            resource['allow_automation_writes'] != true)
          _notice(
            '${resource['http_method']} modifica datos y aún no está autorizado '
            'para el bot. Autorízalo en Integraciones antes de publicar.',
            warning: true,
          ),
      ],
    );
  }

  Widget _documentation() {
    final document = _document;
    final importControls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Importa el archivo OpenAPI/Swagger (JSON o YAML) o pega su URL '
          'pública HTTPS. Solo se lee la documentación: no se ejecuta ninguna '
          'operación.',
          style: TextStyle(color: _muted),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('openapi-file'),
              onPressed: !_editable
                  ? null
                  : () => _importDocument(fromUrl: false),
              icon: const Icon(Icons.upload_file),
              label: const Text('Importar archivo'),
            ),
            SizedBox(
              width: 420,
              child: TextField(
                key: const ValueKey('openapi-url'),
                controller: _url,
                enabled: _editable,
                decoration: const InputDecoration(
                  labelText: 'URL de la documentación',
                  hintText: 'https://api.ejemplo.com/openapi.json',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            OutlinedButton.icon(
              key: const ValueKey('openapi-url-load'),
              onPressed: !_editable
                  ? null
                  : () => _importDocument(fromUrl: true),
              icon: const Icon(Icons.cloud_download_outlined),
              label: const Text('Leer URL'),
            ),
          ],
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F9FC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE1E6EE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.menu_book_outlined, color: _apiColor),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Documentación OpenAPI (opcional)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (document != null && widget.enabled)
                TextButton(
                  onPressed: () => setState(() => _showImport = !_showImport),
                  child: Text(_showImport ? 'Ocultar' : 'Cambiar documento'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_documentBusy) const LinearProgressIndicator(),
          if (document == null || _showImport) importControls,
          if (_documentError != null) _notice(_documentError!, error: true),
          if (_documentNotice != null) _notice(_documentNotice!, warning: true),
          if (document != null) ..._documentDetails(document),
        ],
      ),
    );
  }

  List<Widget> _documentDetails(OpenApiDocument document) {
    final base = Uri.tryParse('${_integration?['base_url'] ?? ''}');
    final server = document.servers.isEmpty
        ? null
        : Uri.tryParse(document.servers.first);
    final authType = '${_integration?['auth_type'] ?? ''}';
    final term = _search.text.trim().toLowerCase();
    final operations = document.operations
        .where(
          (op) =>
              term.isEmpty ||
              '${op.title} ${op.method} ${op.path} ${op.description}'
                  .toLowerCase()
                  .contains(term),
        )
        .toList();
    return [
      const SizedBox(height: 8),
      Text(
        '${document.title}${document.version.isEmpty ? '' : ' · v${document.version}'} · '
        '${document.specVersion} · ${document.operations.length} operaciones',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      if (_documentSource.isNotEmpty)
        Text(
          'Origen: $_documentSource',
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
      if (server != null &&
          base != null &&
          (server.host.isNotEmpty && server.origin != base.origin))
        _notice(
          'El servidor documentado (${server.origin}) no coincide con la URL '
          'de la integración (${base.origin}). ITOne siempre usa la URL de la '
          'integración.',
          warning: true,
        ),
      if (document.security.isNotEmpty) ...[
        const SizedBox(height: 10),
        const Text(
          'Autenticación',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        for (final security in document.security)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  security.compatible
                      ? Icons.check_circle_outline
                      : Icons.block_outlined,
                  size: 18,
                  color: security.compatible
                      ? const Color(0xFF218C4E)
                      : const Color(0xFFC62828),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    security.compatible
                        ? '${security.label}: compatible'
                              '${security.itoneType == authType ? ' (es la que usa tu integración)' : ''}.'
                        : '${security.label}: ${security.reason}',
                  ),
                ),
              ],
            ),
          ),
      ],
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('openapi-search'),
        controller: _search,
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search),
          hintText: 'Buscar operación por nombre, método o ruta',
          border: OutlineInputBorder(),
          isDense: true,
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 8),
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: Color(0xFFE1E6EE)),
          ),
          clipBehavior: Clip.antiAlias,
          child: operations.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No hay operaciones que coincidan.'),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: operations.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, index) => _operationTile(operations[index]),
                ),
        ),
      ),
      if (_operation != null) _operationDetails(_operation!),
    ];
  }

  Widget _operationTile(OpenApiOperation op) {
    final blocked = op.blockers.isNotEmpty;
    return ListTile(
      key: ValueKey('operation-${op.method}-${op.path}'),
      selected: identical(op, _operation),
      selectedTileColor: const Color(0xFFEAF1FF),
      enabled: _editable && !blocked,
      onTap: () => _selectOperation(op),
      leading: methodTag(op.method),
      title: Text(
        op.title,
        style: TextStyle(
          decoration: op.deprecated ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(op.path, style: const TextStyle(fontFamily: 'monospace')),
          if (op.description.isNotEmpty && op.description != op.title)
            Text(op.description, maxLines: 2, overflow: TextOverflow.ellipsis),
          if (op.deprecated) const Text('Obsoleta según la documentación.'),
          for (final blocker in op.blockers)
            Text(blocker, style: const TextStyle(color: Color(0xFFC62828))),
        ],
      ),
    );
  }

  Widget _operationDetails(OpenApiOperation op) {
    final match = _matchingResource(op);
    final optionalQuery = op.query.where(
      (p) => !p.required && !_queryRows.any((r) => r.name == p.name),
    );
    final optionalBody = op.method == 'GET'
        ? const <OpenApiParameter>[]
        : op.bodyFields.where(
            (p) => p.simple && !_bodyRows.any((r) => r.name == p.name),
          );
    final complex = op.bodyFields.where((p) => !p.simple);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        if (match != null)
          _notice('Operación seleccionada: usa el recurso «${match['name']}».')
        else ...[
          _notice(
            'No existe un recurso habilitado para ${op.method} '
            '${_resourcePath(op)}. Créalo para poder probar y usar esta operación.'
            '${op.method == 'GET' ? '' : ' Al ser una escritura, después debes autorizarla en Integraciones.'}',
            warning: true,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton.icon(
                key: const ValueKey('create-resource'),
                onPressed: _editable ? _createResource : null,
                icon: const Icon(Icons.add_link),
                label: const Text('Crear recurso'),
              ),
            ),
          ),
        ],
        if (optionalQuery.isNotEmpty || optionalBody.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text(
            'Datos opcionales de la documentación (toca para agregar)',
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in optionalQuery)
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: Text('${p.name} (consulta)'),
                  tooltip: p.description.isEmpty ? null : p.description,
                  onPressed: !_editable || _queryLock != null
                      ? null
                      : () => setState(() {
                          _addDocumented(_queryRows, p);
                          _encodeRows(false);
                        }),
                ),
              for (final p in optionalBody)
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: Text('${p.name} (cuerpo)'),
                  tooltip: p.description.isEmpty ? null : p.description,
                  onPressed: !_editable || _bodyLock != null
                      ? null
                      : () => setState(() {
                          _addDocumented(_bodyRows, p);
                          _encodeRows(true);
                        }),
                ),
            ],
          ),
        ],
        if (complex.isNotEmpty)
          _notice(
            'Campos con listas u objetos (${complex.map((p) => p.name).join(', ')}): '
            'configúralos en Avanzado.',
          ),
      ],
    );
  }

  Widget _rows(String title, String help, bool body) {
    final rows = body ? _bodyRows : _queryRows;
    final lock = body ? _bodyLock : _queryLock;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(help, style: const TextStyle(color: _muted, fontSize: 13)),
        const SizedBox(height: 8),
        if (lock != null)
          _notice(
            '$lock La edición visual está desactivada para esta parte; '
            'corrígela en Avanzado.',
            warning: true,
          )
        else ...[
          if (rows.isEmpty)
            const Text(
              'Sin datos. Agrega uno si la API lo necesita.',
              style: TextStyle(color: _muted),
            ),
          for (var i = 0; i < rows.length; i++) _fieldRow(rows[i], body),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: ValueKey('add-${body ? 'body' : 'query'}'),
              onPressed: !_editable
                  ? null
                  : () => setState(() {
                      rows.add(
                        ApiField(
                          mode: widget.variables.isEmpty
                              ? ApiValueMode.fixed
                              : ApiValueMode.variable,
                        ),
                      );
                      _encodeRows(body);
                    }),
              icon: const Icon(Icons.add),
              label: Text(body ? 'Agregar campo' : 'Agregar parámetro'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _fieldRow(ApiField field, bool body) {
    final rows = body ? _bodyRows : _queryRows;
    final index = rows.indexOf(field);
    final prefix = '${body ? 'body' : 'query'}-$index';
    final name = TextField(
      key: ValueKey('$prefix-name'),
      controller: _controller(_names, field, field.name),
      enabled: _editable,
      decoration: InputDecoration(
        labelText: field.required ? 'Parámetro *' : 'Parámetro',
        hintText: 'Ej.: cedula',
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      onChanged: (value) => setState(() {
        field.name = value;
        _encodeRows(body);
      }),
    );
    final mode = DropdownButtonFormField<ApiValueMode>(
      key: ValueKey('$prefix-mode-${field.mode.name}'),
      initialValue: field.mode,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Tipo de valor',
        border: OutlineInputBorder(),
        isDense: true,
      ),
      items: const [
        DropdownMenuItem(
          value: ApiValueMode.variable,
          child: Text('Variable del flujo'),
        ),
        DropdownMenuItem(value: ApiValueMode.fixed, child: Text('Texto fijo')),
        DropdownMenuItem(
          value: ApiValueMode.combined,
          child: Text('Texto con variables'),
        ),
      ],
      onChanged: !_editable
          ? null
          : (next) {
              if (next == null || next == field.mode) return;
              setState(() {
                final previous = field.mode;
                field.mode = next;
                field.value = switch (next) {
                  ApiValueMode.variable =>
                    widget.variables.contains(field.name) ? field.name : '',
                  ApiValueMode.combined =>
                    previous == ApiValueMode.variable && field.value.isNotEmpty
                        ? '{{${field.value}}}'
                        : field.value,
                  ApiValueMode.fixed => '',
                };
                if (next != ApiValueMode.variable) {
                  _controller(_values, field, '').text = field.value;
                }
                _encodeRows(body);
              });
            },
    );
    final variables = {
      ...widget.variables,
      if (field.mode == ApiValueMode.variable && field.value.isNotEmpty)
        field.value,
    }.toList()..sort();
    final Widget value = field.mode == ApiValueMode.variable
        ? DropdownButtonFormField<String>(
            key: ValueKey('$prefix-variable-${field.value}'),
            initialValue: field.value.isEmpty ? null : field.value,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Variable',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            hint: const Text('Elige una variable'),
            selectedItemBuilder: (_) => [
              for (final v in variables)
                Align(alignment: Alignment.centerLeft, child: variableTag(v)),
            ],
            items: [
              for (final v in variables)
                DropdownMenuItem(value: v, child: variableTag(v)),
            ],
            onChanged: !_editable
                ? null
                : (v) => setState(() {
                    field.value = v ?? '';
                    _encodeRows(body);
                  }),
          )
        : TextField(
            key: ValueKey('$prefix-value'),
            controller: _controller(_values, field, field.value),
            enabled: _editable,
            decoration: InputDecoration(
              labelText: field.mode == ApiValueMode.fixed
                  ? 'Valor'
                  : 'Texto con variables',
              hintText: field.mode == ApiValueMode.fixed
                  ? 'Ej.: activo'
                  : 'Ej.: Paciente {{cedula}}',
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (v) => setState(() {
              field.value = v;
              _encodeRows(body);
            }),
          );
    final remove = IconButton(
      key: ValueKey('$prefix-remove'),
      tooltip: 'Eliminar ${field.name.isEmpty ? 'fila' : field.name}',
      onPressed: !_editable
          ? null
          : () => setState(() {
              rows.remove(field);
              _forget(field);
              _encodeRows(body);
            }),
      icon: const Icon(Icons.delete_outline),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth < 640
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: name),
                          remove,
                        ],
                      ),
                      const SizedBox(height: 8),
                      mode,
                      const SizedBox(height: 8),
                      value,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: name),
                      const SizedBox(width: 10),
                      SizedBox(width: 210, child: mode),
                      const SizedBox(width: 10),
                      Expanded(flex: 4, child: value),
                      remove,
                    ],
                  ),
          ),
          if (field.mode == ApiValueMode.combined &&
              widget.variables.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final v in widget.variables)
                    ActionChip(
                      label: Text('+ $v'),
                      visualDensity: VisualDensity.compact,
                      onPressed: !_editable
                          ? null
                          : () => setState(() {
                              field.value = '${field.value}{{$v}}';
                              _controller(_values, field, '').text =
                                  field.value;
                              _encodeRows(body);
                            }),
                    ),
                ],
              ),
            ),
          if (field.documented || field.required)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [
                  if (field.required) 'Obligatorio',
                  'Tipo: ${field.type}',
                  if (field.description.isNotEmpty) field.description,
                ].join(' · '),
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sending() => _section(
    2,
    'DATOS QUE SE ENVÍAN',
    'Qué información del cliente o del flujo recibe la API.',
    [
      _rows(
        'Parámetros de consulta',
        'Se agregan a la URL. Ej.: cedula → variable cedula envía '
            '/pacientes?cedula=1234567890.',
        false,
      ),
      const Divider(height: 28),
      if (_method == 'GET') ...[
        const Text(
          'Cuerpo de la solicitud',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const Text(
          'Las consultas GET no envían cuerpo; usa parámetros de consulta.',
          style: TextStyle(color: _muted, fontSize: 13),
        ),
        if (_body.text.trim().isNotEmpty && _body.text.trim() != '{}')
          _notice(
            'Este bloque tiene un cuerpo guardado que no se enviará con GET. '
            'Puedes borrarlo en Avanzado.',
            warning: true,
          ),
      ] else
        _rows(
          'Cuerpo de la solicitud',
          'Se envía como JSON. Ej.: documento → variable cedula.',
          true,
        ),
      if (_rowsError != null) _notice(_rowsError!, error: true),
    ],
  );

  bool _emptyBody(Object? body) =>
      body == null ||
      (body is String && body.trim().isEmpty) ||
      (body is List && body.isEmpty) ||
      (body is Map && body.isEmpty);

  Widget _testSection() {
    final variables = _testVariables.toList()..sort();
    for (final v in variables) {
      _samples.putIfAbsent(v, TextEditingController.new);
    }
    final result = _result;
    final ok = result?['ok'] == true;
    final body = result?['body'];
    final pretty = result == null
        ? ''
        : body is String
        ? body
        : const JsonEncoder.withIndent('  ').convert(body);
    return _section(
      3,
      'PROBAR CONSULTA',
      'Ejecuta la operación real desde el servidor de ITOne con datos de '
          'ejemplo. Las credenciales nunca llegan al navegador.',
      [
        if (variables.isEmpty)
          const Text(
            'Esta consulta no usa variables; se enviará tal como está.',
            style: TextStyle(color: _muted),
          )
        else ...[
          const Text('Valores de prueba para las variables'),
          const SizedBox(height: 8),
          for (final v in variables)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 200,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: variableTag(v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: ValueKey('sample-$v'),
                      controller: _samples[v],
                      enabled: !_testing,
                      decoration: const InputDecoration(
                        hintText: 'Ej.: 1234567890',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            key: const ValueKey('api-test'),
            onPressed: widget.enabled && !_testing ? _runTest : null,
            icon: _testing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow),
            label: Text(_testing ? 'Probando…' : 'Probar consulta'),
          ),
        ),
        if (_testError != null)
          _notice(
            _uncertain
                ? 'Resultado incierto: $_testError No se sabe si la API '
                      'procesó la solicitud. ${_match && _method == 'GET' ? 'En el bot, como es una consulta (GET), seguiría por Error con los datos vacíos.' : 'En el bot, la conversación se pausa para revisión humana y no se reintenta.'}'
                : 'No se pudo probar: $_testError',
            error: true,
          ),
        if (result != null) ...[
          _notice(
            ok
                ? 'Funcionó · HTTP ${result['status_code']}. En el flujo seguiría por Éxito.'
                : 'La API respondió con error · HTTP ${result['status_code']}. '
                      'En el flujo seguiría por Error.',
            error: !ok,
          ),
          if (ok && _match)
            _matchPreview(result)
          else if (ok && _emptyBody(body))
            _notice(
              'La respuesta llegó vacía. Aun así sigue por Éxito: no significa '
              'que se haya encontrado el paciente. Activa «Indicar si se '
              'encontró» en el paso 4 para distinguirlo.',
              warning: true,
            ),
          const SizedBox(height: 8),
          const Text(
            'Datos recibidos',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0F1F33),
              borderRadius: BorderRadius.circular(10),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                pretty.length > 6000
                    ? '${pretty.substring(0, 6000)}\n…'
                    : pretty.isEmpty
                    ? '(vacío)'
                    : pretty,
                style: const TextStyle(
                  color: Color(0xFFDDE7F3),
                  fontFamily: 'monospace',
                  fontSize: 12,
                ),
              ),
            ),
          ),
          if (widget.enabled)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  final fixture = jsonEncode({
                    'ok': result['ok'],
                    'status_code': result['status_code'],
                    'body': body,
                  });
                  setState(() {
                    if (fixture.length > 1000) {
                      _saveError =
                          'La respuesta supera 1000 caracteres; no se puede '
                          'usar como respuesta de simulación.';
                    } else {
                      _simulation.text = fixture;
                      _saveError = null;
                    }
                  });
                },
                icon: const Icon(Icons.science_outlined),
                label: const Text('Usar como respuesta del simulador'),
              ),
            ),
        ],
      ],
    );
  }

  String _originLabel(FieldOrigin origin) => switch (origin) {
    FieldOrigin.observed => 'Recibido en la prueba',
    FieldOrigin.documented => 'Solo documentado',
    FieldOrigin.both => 'Recibido y documentado',
  };

  Widget _fieldTile(ResponseField field) {
    final mapped = _outputs.where((o) => o.path == field.path).firstOrNull;
    final notes = [
      if (field.type == 'lista' && field.length != null)
        field.length == 0
            ? 'Lista vacía en la prueba: los campos de sus elementos quedarán vacíos.'
            : 'Lista con ${field.length} elemento${field.length == 1 ? '' : 's'}. '
                  'Normalmente se usa el Elemento 1.',
      if (field.type == 'lista' && field.length == null)
        'Lista: normalmente se usa el Elemento 1.',
      if (field.type == 'nulo')
        'Llegó vacío (null): la variable quedaría vacía.',
      if (!field.selectable)
        'El nombre tiene caracteres especiales; no se puede guardar.',
      if (field.description.isNotEmpty) field.description,
    ];
    return Padding(
      key: ValueKey('field-${field.path}'),
      padding: EdgeInsets.only(left: 12.0 + field.depth * 18, right: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFEFF2F6))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              switch (field.type) {
                'lista' => Icons.format_list_numbered,
                'objeto' => Icons.folder_open_outlined,
                'número' => Icons.numbers,
                'sí/no' => Icons.toggle_on_outlined,
                'nulo' => Icons.remove_circle_outline,
                _ => Icons.text_fields,
              },
              size: 18,
              color: _apiColor,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        field.label,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      _tag(field.type, _muted),
                      _tag(
                        _originLabel(field.origin),
                        field.origin == FieldOrigin.documented
                            ? const Color(0xFF9A6200)
                            : const Color(0xFF218C4E),
                      ),
                    ],
                  ),
                  if (field.sample != null && !field.container)
                    Text(
                      'Ejemplo: ${field.sample}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  Text(
                    field.path,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                  for (final note in notes)
                    Text(
                      note,
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                ],
              ),
            ),
            if (mapped != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_forward, size: 16, color: _muted),
                    const SizedBox(width: 4),
                    variableTag(mapped.name.text),
                  ],
                ),
              )
            else if (field.selectable && field.path != 'body')
              TextButton.icon(
                key: ValueKey('map-${field.path}'),
                onPressed: !_editable || _outputsLock != null
                    ? null
                    : () => _addOutput(field),
                icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                label: const Text('Guardar en variable'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _saving() {
    final scalarPaths = {
      for (final f in _fields)
        if (f.selectable && !f.container && f.path != 'body') f.path,
    };
    return _section(
      4,
      'DATOS QUE SE GUARDAN',
      'Elige qué campos de la respuesta quedan disponibles como variables.',
      [
        TextField(
          key: const ValueKey('api-result-variable'),
          controller: _resultVariable,
          enabled: _editable,
          decoration: const InputDecoration(
            labelText: 'Nombre de la respuesta completa',
            hintText: 'api_result',
            helperText: 'Guarda la respuesta entera. Ej.: paciente permite usar {{paciente.status_code}}.',
            helperMaxLines: 2,
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        const Text(
          'Campos de la respuesta',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        if (_fields.isEmpty)
          _notice(
            'Prueba la consulta o importa la documentación OpenAPI para ver '
            'aquí los campos que devuelve la API.',
          )
        else ...[
          const Text(
            'Toca «Guardar en variable» en el campo que necesitas. En listas, '
            '«Elemento 1» es el primer resultado.',
            style: TextStyle(color: _muted, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 360),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFE1E6EE)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ListView.builder(
              key: const ValueKey('response-explorer'),
              shrinkWrap: true,
              itemCount: _fields.length,
              itemBuilder: (_, index) => _fieldTile(_fields[index]),
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'Variables que se guardan',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        if (_outputsLock != null)
          _notice(
            '$_outputsLock Corrígelo en Avanzado para editarlo aquí.',
            warning: true,
          )
        else if (_outputs.isEmpty)
          const Text(
            'Aún no guardas campos. Ej.: nombres → paciente_nombres.',
            style: TextStyle(color: _muted),
          )
        else
          for (var i = 0; i < _outputs.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(
                      _outputs[i].path,
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.arrow_forward, color: _muted),
                  ),
                  Expanded(
                    flex: 4,
                    child: TextField(
                      key: ValueKey('output-name-$i'),
                      controller: _outputs[i].name,
                      enabled: _editable,
                      decoration: const InputDecoration(
                        labelText: 'Variable del flujo',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setState(_encodeOutputs),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dejar de guardar ${_outputs[i].path}',
                    onPressed: !_editable
                        ? null
                        : () => setState(() {
                            _outputs.removeAt(i).name.dispose();
                            _encodeOutputs();
                          }),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ),
        if (_outputs.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Úsalas en mensajes, por ejemplo: Hola {{paciente_nombres}}. '
              'Si el campo no llega, está vacío (null) o la lista viene vacía, '
              'la variable queda vacía. Si la API falla, todas quedan vacías.',
              style: TextStyle(color: _muted, fontSize: 13),
            ),
          ),
        const SizedBox(height: 8),
        _matchCard(),
        const SizedBox(height: 8),
        ExpansionTile(
          key: const ValueKey('patient-record'),
          tilePadding: EdgeInsets.zero,
          title: const Text('Completar ficha del paciente (opcional)'),
          subtitle: const Text(
            'Solo después de una respuesta exitosa. No uses horarios '
            'disponibles como si fueran una cita confirmada.',
          ),
          children: [
            for (final entry in patientPathLabels.entries)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: DropdownButtonFormField<String>(
                  key: ValueKey('${entry.key}-${_patient[entry.key]}'),
                  initialValue: _patient[entry.key],
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: entry.value,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('No usar')),
                    for (final path in {
                      ...scalarPaths,
                      if (_patient[entry.key]!.isNotEmpty) _patient[entry.key]!,
                    })
                      DropdownMenuItem(
                        value: path,
                        child: Text(
                          path,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ),
                  ],
                  onChanged: !_editable
                      ? null
                      : (v) => setState(() => _patient[entry.key] = v ?? ''),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 8),
              child: DropdownButtonFormField<String>(
                initialValue: _status,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Estado de la cita al completar esta API',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(value: '', child: Text('No modificar')),
                  DropdownMenuItem(
                    value: 'Programada',
                    child: Text('Programada'),
                  ),
                  DropdownMenuItem(
                    value: 'Cancelada',
                    child: Text('Cancelada'),
                  ),
                ],
                onChanged: !_editable
                    ? null
                    : (v) => setState(() => _status = v ?? ''),
              ),
            ),
          ],
        ),
      ],
    );
  }

  String get _matchName {
    final name = _matchVariable.text.trim();
    return name.isEmpty ? 'paciente_encontrado' : name;
  }

  Widget _matchPreview(Map<String, dynamic> result) {
    final found = apiMatchOutcome(result, _matchPath);
    return _notice(switch (found) {
      'si' =>
        'Se encontró exactamente un registro: $_matchName = «si». '
            'Sigue por Éxito y guarda los datos.',
      'no' =>
        'La lista llegó vacía: $_matchName = «no». Sigue por Éxito y los '
            'datos guardados quedan vacíos.',
      _ =>
        'La respuesta no es una lista con un único registro en '
            '$_matchPath (varios registros o formato inesperado). En el '
            'flujo seguiría por Error con los datos vacíos.',
    }, warning: found == null);
  }

  Widget _matchCard() {
    final lists = {
      'body',
      for (final f in _fields)
        if (f.selectable && f.type == 'lista') f.path,
      _matchPath,
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE1E6EE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const ValueKey('api-match-toggle'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Indicar si se encontró el registro'),
            subtitle: const Text(
              'Guarda «si» o «no» según cuántos registros devuelve la API, '
              'sin deducirlo solo del HTTP 200.',
            ),
            value: _match,
            onChanged: !_editable ? null : (v) => setState(() => _match = v),
          ),
          if (_match) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('api-match-variable'),
                    controller: _matchVariable,
                    enabled: _editable,
                    decoration: const InputDecoration(
                      labelText: 'Variable del resultado',
                      hintText: 'paciente_encontrado',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('api-match-path-$_matchPath'),
                    initialValue: _matchPath,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Lista de registros',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      for (final path in lists)
                        DropdownMenuItem(
                          value: path,
                          child: Text(
                            path == 'body' ? 'Respuesta completa (body)' : path,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: !_editable
                        ? null
                        : (v) => setState(() => _matchPath = v ?? 'body'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final (icon, color, text) in [
              (
                Icons.check_circle_outline,
                const Color(0xFF218C4E),
                'Exactamente un registro → $_matchName = «si», sigue por '
                    'Éxito y guarda los datos.',
              ),
              (
                Icons.person_off_outlined,
                const Color(0xFF8A6D1F),
                'Lista vacía [] → $_matchName = «no», sigue por Éxito y '
                    'limpia los datos guardados.',
              ),
              (
                Icons.error_outline,
                const Color(0xFFC62828),
                'Error HTTP, sin respuesta a tiempo, varios registros o formato '
                    'inesperado → datos vacíos y sigue por Error.',
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 18, color: color),
                    const SizedBox(width: 8),
                    Expanded(child: Text(text)),
                  ],
                ),
              ),
            Text(
              'Después de Éxito, agrega un bloque Condición con variable '
              '$_matchName y «Es igual a» si (sin tilde) para separar '
              'paciente encontrado de no encontrado.',
              style: const TextStyle(color: _muted, fontSize: 13),
            ),
            if (_result?['ok'] == true) _matchPreview(_result!),
          ],
        ],
      ),
    );
  }

  Widget _continuation() => _section(
    5,
    'CONTINUACIÓN DEL FLUJO',
    'Hacia dónde sigue la conversación según el resultado.',
    [
      for (final output in widget.outputs)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE1E6EE)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                output.port == 'Éxito'
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                color: output.port == 'Éxito'
                    ? const Color(0xFF218C4E)
                    : const Color(0xFFC62828),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${output.port} → ${output.target ?? 'Sin conectar'}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(switch ((output.port == 'Éxito', _match)) {
                      (true, true) =>
                        'Se encontró un registro ($_matchName = «si») o la '
                            'lista llegó vacía ($_matchName = «no»).',
                      (true, false) =>
                        'La API respondió correctamente (HTTP 2xx). '
                            'También sigue por aquí si respondió bien pero '
                            'sin datos.',
                      (false, true) =>
                        'Error HTTP, sin respuesta a tiempo, varios '
                            'registros o formato inesperado. Los datos '
                            'guardados y $_matchName quedan vacíos.',
                      (false, false) =>
                        'La API respondió con error (HTTP 4xx/5xx). Las '
                            'variables guardadas quedan vacías.',
                    }, style: const TextStyle(color: _muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      Text(
        _match && _method == 'GET'
            ? 'Conecta las salidas desde el panel del bloque o arrastrando en '
                  'el lienzo. Si la consulta no responde a tiempo sigue por '
                  'Error; nunca se reintenta.'
            : 'Conecta las salidas desde el panel del bloque o arrastrando en '
                  'el lienzo. Si la API no responde a tiempo o el resultado es '
                  'incierto, la conversación se pausa para revisión humana; '
                  'nunca se reintenta.',
        style: const TextStyle(color: _muted, fontSize: 13),
      ),
      if (!_match)
        _notice(
          'Una respuesta vacía (paciente no encontrado) también sigue por '
          'Éxito. Para distinguirlo, activa «Indicar si se encontró el '
          'registro» en el paso 4 y usa una Condición después de Éxito.',
          warning: true,
        ),
    ],
  );

  Widget _advanced() => Card(
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: Color(0xFFE1E6EE)),
    ),
    child: ExpansionTile(
      key: const ValueKey('api-advanced'),
      shape: const Border(),
      leading: const Icon(Icons.code),
      title: const Text('Avanzado (JSON)'),
      subtitle: const Text(
        'Solo si necesitas estructuras que el modo visual no cubre. Se '
        'mantiene sincronizado con las secciones de arriba.',
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        for (final (key, label, controller, onChanged) in [
          (
            'raw-query',
            'Parámetros de consulta (JSON)',
            _query,
            () => _parseRows(false),
          ),
          (
            'raw-body',
            'Cuerpo de la solicitud (JSON)',
            _body,
            () => _parseRows(true),
          ),
          (
            'raw-output-map',
            'Datos que se guardan (JSON: variable → campo)',
            _outputMap,
            _parseOutputs,
          ),
          (
            'raw-result-path',
            'Guardar en la respuesta completa solo este campo (opcional, ej. body.estado)',
            _resultPath,
            () {},
          ),
          (
            'raw-simulation',
            'Respuesta ficticia para el simulador (JSON)',
            _simulation,
            () {},
          ),
        ])
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextField(
              key: ValueKey(key),
              controller: controller,
              enabled: _editable,
              maxLength: 1000,
              minLines: 1,
              maxLines: 6,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              decoration: InputDecoration(
                labelText: label,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {
                onChanged();
                _rowsError = null;
                _saveError = null;
              }),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      backgroundColor: const Color(0xFFF5F7FA),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 1080,
          maxHeight: size.height * .9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(24, 18, 12, 18),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: _apiColor,
                    child: Icon(Icons.api, color: Colors.white),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.enabled
                              ? 'Configurar bloque API'
                              : 'Configuración del bloque API (solo lectura)',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          apiBlockSummary({
                            'resource_id': _resourceId,
                            'query': _query.text,
                            'body': _body.text,
                            'output_map': _outputMap.text,
                          }, _resources),
                          style: const TextStyle(color: _muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                key: const ValueKey('api-editor-scroll'),
                shrinkWrap: true,
                padding: const EdgeInsets.all(20),
                children: [
                  _connection(),
                  _sending(),
                  _testSection(),
                  _saving(),
                  _continuation(),
                  _advanced(),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(28),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_saveError != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _saveError!,
                        key: const ValueKey('api-save-error'),
                        style: const TextStyle(color: Color(0xFFC62828)),
                      ),
                    ),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(widget.enabled ? 'Cancelar' : 'Cerrar'),
                      ),
                      if (widget.enabled) ...[
                        OutlinedButton.icon(
                          key: const ValueKey('api-test-footer'),
                          onPressed: _testing ? null : _runTest,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Probar'),
                        ),
                        FilledButton.icon(
                          key: const ValueKey('api-save'),
                          onPressed: _editable ? _save : null,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Guardar configuración'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
