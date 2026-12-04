import 'dart:convert';

import 'api_block_config.dart';

enum FlowKind {
  start('Inicio'),
  text('Enviar texto'),
  question('Pregunta'),
  options('Opciones'),
  condition('Condición'),
  api('Ejecutar API'),
  review('Revisión de agente'),
  handoff('Transferir a humano'),
  end('Finalizar');

  const FlowKind(this.label);
  final String label;
}

class FlowNode {
  FlowNode(
    this.id,
    this.kind, {
    this.x = 80,
    this.y = 80,
    Map<String, String>? config,
  }) : config = config ?? {};
  final String id;
  final FlowKind kind;
  double x;
  double y;
  final Map<String, String> config;
  String get title => config['title']?.trim().isNotEmpty == true
      ? config['title']!
      : kind.label;
  List<String> get ports => switch (kind) {
    FlowKind.end || FlowKind.handoff => [],
    FlowKind.options when config['options_mode'] == 'dynamic' => [
      'Siguiente',
      'Sin opciones',
    ],
    FlowKind.options =>
      (config['options'] ?? '')
          .split('|')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(),
    FlowKind.condition => ['Sí', 'No'],
    FlowKind.api => ['Éxito', 'Error'],
    FlowKind.review => ['Aprobada', 'Denegada'],
    _ => ['Siguiente'],
  };
  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'x': x,
    'y': y,
    'config': config,
  };
  factory FlowNode.fromJson(Map<String, dynamic> json) => FlowNode(
    json['id'] as String,
    FlowKind.values.byName(json['kind'] as String),
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    config: Map<String, String>.from(json['config'] as Map),
  );
}

class FlowEdge {
  const FlowEdge(this.from, this.port, this.to);
  final String from;
  final String port;
  final String to;
  Map<String, dynamic> toJson() => {'from': from, 'port': port, 'to': to};
}

class FlowGraph {
  FlowGraph(this.nodes, this.edges);
  final List<FlowNode> nodes;
  final List<FlowEdge> edges;
  Map<String, dynamic> toJson() => {
    'schema': 1,
    'nodes': nodes.map((n) => n.toJson()).toList(),
    'edges': edges.map((e) => e.toJson()).toList(),
  };
  factory FlowGraph.fromJson(Map<String, dynamic> json) {
    if (json['schema'] != 1) {
      throw const FormatException('Versión de flujo no compatible.');
    }
    return FlowGraph(
      (json['nodes'] as List)
          .map((n) => FlowNode.fromJson(Map<String, dynamic>.from(n as Map)))
          .toList(),
      (json['edges'] as List)
          .map(
            (e) => FlowEdge(
              e['from'] as String,
              e['port'] as String,
              e['to'] as String,
            ),
          )
          .toList(),
    );
  }
  FlowGraph copy() => FlowGraph.fromJson(toJson());
  FlowNode node(String id) => nodes.firstWhere((n) => n.id == id);
  List<String> validate() {
    final errors = <String>[];
    if (nodes.isEmpty || nodes.length > 60) {
      errors.add('El flujo debe tener entre 1 y 60 bloques.');
    }
    if (edges.length > 180) {
      errors.add('El flujo admite un máximo de 180 conexiones.');
    }
    if (nodes.map((n) => n.id).toSet().length != nodes.length) {
      errors.add('Hay identificadores duplicados.');
    }
    final starts = nodes.where((n) => n.kind == FlowKind.start).toList();
    if (starts.length != 1) errors.add('Debe existir exactamente un Inicio.');
    final ids = nodes.map((n) => n.id).toSet();
    for (final n in nodes) {
      if (!n.x.isFinite ||
          !n.y.isFinite ||
          n.x.abs() > 1e9 ||
          n.y.abs() > 1e9) {
        errors.add('${n.title}: posición fuera del rango numérico admitido.');
      }
      if ([
            FlowKind.text,
            FlowKind.question,
            FlowKind.options,
          ].contains(n.kind) &&
          (n.config['text'] ?? '').trim().isEmpty) {
        errors.add('${n.title}: falta el mensaje.');
      }
      if ([
            FlowKind.question,
            FlowKind.options,
            FlowKind.condition,
          ].contains(n.kind) &&
          !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,39}$')
              .hasMatch(n.config['variable'] ?? '')) {
        errors.add('${n.title}: variable no válida.');
      }
      if (n.kind == FlowKind.options && n.config['options_mode'] == 'dynamic') {
        if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)*$')
                .hasMatch(n.config['options_source'] ?? '') ||
            !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*$')
                .hasMatch(n.config['option_label'] ?? '') ||
            !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*$')
                .hasMatch(n.config['option_value'] ?? '')) {
          errors.add(
            '${n.title}: configura la lista y los campos de opciones.',
          );
        }
      } else if (n.kind == FlowKind.options &&
          (n.ports.length < 2 ||
              n.ports.length > 6 ||
              n.ports.toSet().length != n.ports.length)) {
        errors.add(
          '${n.title}: usa entre 2 y 6 opciones únicas separadas por |.',
        );
      }
      if (n.kind == FlowKind.condition &&
          (n.config['equals'] ?? '').trim().isEmpty) {
        errors.add('${n.title}: falta el valor de comparación.');
      }
      if (n.config.values.any((v) => v.length > 1000)) {
        errors.add('${n.title}: máximo 1000 caracteres por campo.');
      }
      if ((n.config['patient_field'] ?? '').isNotEmpty &&
          ![
            'none',
            'name',
            'document',
            'eps',
            'coverage',
          ].contains(n.config['patient_field'])) {
        errors.add('${n.title}: campo de ficha no válido.');
      }
      for (final entry in n.config.entries) {
        if (entry.key.startsWith('patient_') &&
            entry.key.endsWith('_path') &&
            entry.value.isNotEmpty &&
            (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)*$')
                    .hasMatch(entry.value) ||
                entry.value
                    .split('.')
                    .any(['__proto__', 'prototype', 'constructor'].contains))) {
          errors.add('${n.title}: ruta de ficha no válida.');
        }
      }
      if (n.kind == FlowKind.api) {
        try {
          final outputs = parseOutputMap(n.config['output_map']);
          final result = n.config['result_variable'] ?? '';
          if (outputs.containsKey(result.isEmpty ? 'api_result' : result)) {
            errors.add(
              '${n.title}: un dato guardado usa el mismo nombre que la respuesta completa.',
            );
          }
        } on FormatException catch (error) {
          errors.add('${n.title}: ${error.message}');
        }
        final matchError = apiMatchError(n.config);
        if (matchError != null) errors.add('${n.title}: $matchError');
      }
      if ((n.config['patient_appointment_status'] ?? '').isNotEmpty &&
          ![
            'Programada',
            'Cancelada',
          ].contains(n.config['patient_appointment_status'])) {
        errors.add('${n.title}: estado de cita no válido.');
      }
      for (final port in n.ports) {
        if (edges.where((e) => e.from == n.id && e.port == port).length != 1) {
          errors.add('${n.title}: conecta la salida "$port" una sola vez.');
        }
      }
    }
    for (final e in edges) {
      if (!ids.contains(e.from) || !ids.contains(e.to)) {
        errors.add('Hay conexiones a bloques inexistentes.');
      } else if (!node(e.from).ports.contains(e.port) ||
          node(e.to).kind == FlowKind.start) {
        errors.add('Conexión no válida: ${e.port}.');
      }
    }
    final visited = <String>{};
    void walk(String id) {
      if (!ids.contains(id) || !visited.add(id)) return;
      for (final e in edges.where((e) => e.from == id)) {
        walk(e.to);
      }
    }

    if (starts.length == 1) walk(starts.single.id);
    if (visited.length != nodes.length) {
      errors.add('Hay bloques sin conexión desde Inicio.');
    }
    return errors.toSet().toList();
  }

  factory FlowGraph.blank() => FlowGraph(
    [
      FlowNode('start', FlowKind.start, x: 100, y: 180),
      FlowNode('end', FlowKind.end, x: 500, y: 180),
    ],
    [const FlowEdge('start', 'Siguiente', 'end')],
  );

  factory FlowGraph.demoAppointments(
    String lookupId,
    String reserveId, [
    String? cancelId,
  ]) {
    FlowNode n(
      String id,
      FlowKind kind,
      double x,
      double y,
      Map<String, String> config,
    ) => FlowNode(id, kind, x: x, y: y, config: config);
    return FlowGraph(
      [
        n('start', FlowKind.start, 40, 100, {}),
        n('patient', FlowKind.question, 320, 100, {
          'title': 'Identificación ficticia',
          'text': 'Esta es una prueba. Escribe DEMO-001 o DEMO-002; no envíes datos personales.',
          'variable': 'cedula',
          'patient_field': 'document',
        }),
        n('search', FlowKind.api, 600, 100, {
          'title': 'Buscar horarios ficticios',
          'resource_id': lookupId,
          'query': '{}',
          'body': '{"cedula":"{{cedula}}"}',
          'result_variable': 'agenda',
          'patient_name_path': 'body.paciente',
          'result_path': '',
          'simulation_response': '{"body":{"paciente":"Ana Ejemplo","horarios":[{"id":"DEMO-H1","nombre":"Lunes 09:00"},{"id":"DEMO-H2","nombre":"Martes 10:00"},{"id":"DEMO-H3","nombre":"Miércoles 11:00"}]}}',
        }),
        if (cancelId != null)
          n('action', FlowKind.options, 740, 300, {
            'text': 'Hola {{agenda.body.paciente}}. ¿Qué deseas hacer con tu cita ficticia?',
            'variable': 'accion',
            'options': 'Programar o reprogramar|Cancelar cita',
          }),
        n('choice', FlowKind.options, 880, 100, {
          'title': 'Escoger horario ficticio',
          'text': 'Selecciona un horario de prueba:',
          'variable': 'horario',
          'options_mode': 'dynamic',
          'options_source': 'agenda.body.horarios',
          'option_label': 'nombre',
          'option_value': 'id',
        }),
        n('book', FlowKind.api, 1160, 100, {
          'title': 'Asignar o cambiar cita ficticia',
          'resource_id': reserveId,
          'query': '{}',
          'body': '{"cedula":"{{cedula}}","horario":"{{horario}}"}',
          'result_variable': 'reserva',
          'patient_last_appointment_path': 'body.horario',
          'patient_professional_path': 'body.profesional',
          'patient_appointment_status': 'Programada',
          'result_path': '',
          'simulation_response': '{"body":{"horario":"Horario ficticio"}}',
        }),
        n('success', FlowKind.text, 1440, 100, {
          'text':
              'Cita de prueba: {{reserva.body.horario}}. No es una cita real.',
        }),
        n('end', FlowKind.end, 1720, 100, {}),
        n('failure', FlowKind.text, 880, 450, {
          'text': 'No encontramos el paciente ficticio o no hay horarios disponibles. Pasaremos a atención humana.',
        }),
        n('human', FlowKind.handoff, 1160, 450, {}),
        if (cancelId != null) ...[
          n('cancel', FlowKind.api, 1160, 700, {
            'title': 'Cancelar cita ficticia',
            'resource_id': cancelId,
            'query': '{}',
            'body': '{"cedula":"{{cedula}}"}',
            'result_variable': 'cancelacion',
            'patient_appointment_status': 'Cancelada',
            'simulation_response':
                '{"body":{"mensaje":"Cita ficticia cancelada."}}',
          }),
          n('cancel-success', FlowKind.text, 1440, 700, {
            'text': '{{cancelacion.body.mensaje}} No es una cita real.',
          }),
        ],
      ],
      [
        const FlowEdge('start', 'Siguiente', 'patient'),
        const FlowEdge('patient', 'Siguiente', 'search'),
        FlowEdge('search', 'Éxito', cancelId == null ? 'choice' : 'action'),
        if (cancelId != null) ...[
          const FlowEdge('action', 'Programar o reprogramar', 'choice'),
          const FlowEdge('action', 'Cancelar cita', 'cancel'),
          const FlowEdge('cancel', 'Éxito', 'cancel-success'),
          const FlowEdge('cancel', 'Error', 'failure'),
          const FlowEdge('cancel-success', 'Siguiente', 'end'),
        ],
        const FlowEdge('search', 'Error', 'failure'),
        const FlowEdge('choice', 'Siguiente', 'book'),
        const FlowEdge('choice', 'Sin opciones', 'failure'),
        const FlowEdge('book', 'Éxito', 'success'),
        const FlowEdge('book', 'Error', 'failure'),
        const FlowEdge('success', 'Siguiente', 'end'),
        const FlowEdge('failure', 'Siguiente', 'human'),
      ],
    );
  }

  factory FlowGraph.patientTemplate() {
    FlowNode n(
      String id,
      FlowKind kind,
      double x,
      double y,
      Map<String, String> c,
    ) => FlowNode(id, kind, x: x, y: y, config: c);
    return FlowGraph(
      [
        n('start', FlowKind.start, 450, 40, {}),
        n('coverage', FlowKind.options, 450, 260, {
          'text': '¿Tu solicitud es por EPS o particular?',
          'variable': 'tipo',
          'patient_field': 'coverage',
          'options': 'EPS|Particular',
        }),
        n('eps', FlowKind.question, 100, 650, {
          'text': 'Indica tu EPS ficticia.',
          'variable': 'eps',
          'patient_field': 'eps',
        }),
        n('eps_service', FlowKind.question, 100, 970, {
          'text': '¿Qué servicio necesitas? Usa datos ficticios.',
          'variable': 'servicio',
        }),
        n('service', FlowKind.question, 800, 650, {
          'text': '¿Qué servicio particular necesitas?',
          'variable': 'servicio',
        }),
        n('exam', FlowKind.question, 800, 970, {
          'text': '¿Tienes examen médico? Indica su nombre ficticio o escribe "No tengo".',
          'variable': 'examen',
        }),
        n('api', FlowKind.api, 450, 1300, {}),
        n('review', FlowKind.review, 100, 1600, {}),
        n('pending', FlowKind.text, 0, 1900, {
          'text': 'Revisión simulada completada. Solicitud pendiente, sin confirmar cita.',
        }),
        n('denied', FlowKind.text, 400, 1900, {
          'text': 'Solicitud denegada. Motivo: {{motivo_denegacion}}. Puedes continuar con atención humana.',
        }),
        n('error', FlowKind.text, 800, 1600, {
          'text': 'No fue posible consultar el sistema. Transferimos a un agente, sin confirmar la solicitud.',
        }),
        n('human', FlowKind.handoff, 650, 2250, {}),
        n('end', FlowKind.end, 0, 2250, {}),
      ],
      [
        const FlowEdge('start', 'Siguiente', 'coverage'),
        const FlowEdge('coverage', 'EPS', 'eps'),
        const FlowEdge('coverage', 'Particular', 'service'),
        const FlowEdge('eps', 'Siguiente', 'eps_service'),
        const FlowEdge('eps_service', 'Siguiente', 'api'),
        const FlowEdge('service', 'Siguiente', 'exam'),
        const FlowEdge('exam', 'Siguiente', 'api'),
        const FlowEdge('api', 'Éxito', 'review'),
        const FlowEdge('api', 'Error', 'error'),
        const FlowEdge('review', 'Aprobada', 'pending'),
        const FlowEdge('review', 'Denegada', 'denied'),
        const FlowEdge('pending', 'Siguiente', 'end'),
        const FlowEdge('denied', 'Siguiente', 'human'),
        const FlowEdge('error', 'Siguiente', 'human'),
      ],
    );
  }
}

class FlowRun {
  FlowRun(FlowGraph source) : graph = source.copy() {
    final errors = graph.validate();
    if (errors.isNotEmpty) throw FormatException(errors.join('\n'));
    current = graph.nodes.singleWhere((n) => n.kind == FlowKind.start).id;
    _advance();
  }
  final FlowGraph graph;
  final Map<String, dynamic> variables = {};
  final List<({bool incoming, String text})> messages = [];
  final List<String> trace = [];
  late String current;
  bool finished = false;
  bool failed = false;
  int _steps = 0;
  FlowNode get waiting => graph.node(current);
  String render(String text) =>
      text.replaceAllMapped(RegExp(r'\{\{([a-zA-Z][a-zA-Z0-9_.]*)\}\}'), (m) {
        final value = _valueAt(variables, m[1]!);
        return value is String ? value : jsonEncode(value);
      });
  dynamic _valueAt(dynamic value, String path) {
    for (final part in path.split('.')) {
      if (value is Map && value.containsKey(part)) {
        value = value[part];
      } else if (value is List &&
          int.tryParse(part) != null &&
          int.parse(part) >= 0 &&
          int.parse(part) < value.length) {
        value = value[int.parse(part)];
      } else {
        throw FormatException('Falta la variable $path en ${waiting.title}.');
      }
    }
    return value;
  }

  List<({String label, String value})> get dynamicChoices {
    final n = waiting;
    final source = _valueAt(variables, n.config['options_source']!);
    if (source is! List) {
      throw const FormatException('La fuente debe ser una lista.');
    }
    final choices = source.take(3).map((item) {
      if (item is! Map ||
          item[n.config['option_label']] is! String ||
          item[n.config['option_value']] is! String) {
        throw const FormatException(
          'Faltan campos de opciones en la respuesta ficticia.',
        );
      }
      final label = item[n.config['option_label']] as String;
      final value = item[n.config['option_value']] as String;
      if (label.trim().isEmpty ||
          label.length > 200 ||
          value.trim().isEmpty ||
          value.length > 200) {
        throw const FormatException('Las opciones ficticias no son válidas.');
      }
      return (label: label.trim(), value: value);
    }).toList();
    if (choices.map((choice) => choice.label.toLowerCase()).toSet().length !=
            choices.length ||
        choices.map((choice) => choice.value).toSet().length !=
            choices.length) {
      throw const FormatException('Las opciones ficticias deben ser únicas.');
    }
    return choices;
  }

  void _next(String port) {
    final edge = graph.edges.singleWhere(
      (e) => e.from == current && e.port == port,
    );
    trace.add('${waiting.title} → $port');
    current = edge.to;
  }

  void _advance() {
    for (var i = 0; i < 100; i++) {
      if (++_steps > 1000) {
        throw StateError(
          'La prueba alcanzó 1000 pasos. Reinicia para continuar.',
        );
      }
      final n = waiting;
      switch (n.kind) {
        case FlowKind.start:
          _next('Siguiente');
        case FlowKind.text:
          messages.add((incoming: false, text: render(n.config['text']!)));
          _next('Siguiente');
        case FlowKind.condition:
          final value = variables[n.config['variable']];
          if (value == null) {
            throw FormatException(
              'La condición requiere ${n.config['variable']} antes de continuar.',
            );
          }
          _next(
            value.toString().toLowerCase() ==
                    n.config['equals']!.trim().toLowerCase()
                ? 'Sí'
                : 'No',
          );
        case FlowKind.end:
          finished = true;
          trace.add('Finalizado sin acciones reales.');
          return;
        case FlowKind.handoff:
          messages.add((
            incoming: false,
            text: 'Transferencia humana simulada. No se asignó ningún agente real.',
          ));
          finished = true;
          trace.add('Transferencia simulada.');
          return;
        case FlowKind.options:
          if (n.config['options_mode'] == 'dynamic' && dynamicChoices.isEmpty) {
            _next('Sin opciones');
            continue;
          }
          messages.add((incoming: false, text: render(n.config['text']!)));
          return;
        case FlowKind.question:
          messages.add((incoming: false, text: render(n.config['text']!)));
          return;
        case FlowKind.api || FlowKind.review:
          trace.add('${n.title}: esperando resultado ficticio.');
          return;
      }
    }
    throw StateError(
      'Ciclo automático: se alcanzaron 100 pasos sin esperar una respuesta. '
      'Añade una pregunta o una salida al ciclo y reinicia la prueba.',
    );
  }

  void answer(String value, {String reason = ''}) {
    if (finished) throw StateError('La prueba ya terminó.');
    if (failed) {
      throw StateError('Reinicia la prueba después del error de ejecución.');
    }
    final n = waiting;
    if (value.trim().isEmpty || value.length > 1000) {
      throw const FormatException(
        'Escribe entre 1 y 1000 caracteres ficticios.',
      );
    }
    String port;
    switch (n.kind) {
      case FlowKind.question:
        variables[n.config['variable']!] = value.trim();
        port = 'Siguiente';
      case FlowKind.options:
        if (n.config['options_mode'] == 'dynamic') {
          final choice = dynamicChoices
              .where((choice) => choice.label == value)
              .firstOrNull;
          if (choice == null) {
            throw const FormatException('Selecciona una opción del bloque.');
          }
          variables[n.config['variable']!] = choice.value;
          port = 'Siguiente';
        } else {
          if (!n.ports.contains(value)) {
            throw const FormatException('Selecciona una opción del bloque.');
          }
          variables[n.config['variable']!] = value;
          port = value;
        }
      case FlowKind.api || FlowKind.review:
        if (!n.ports.contains(value)) {
          throw const FormatException('Resultado simulado no válido.');
        }
        if (n.kind == FlowKind.review && value == 'Denegada') {
          if (reason.trim().isEmpty || reason.length > 1000) {
            throw const FormatException(
              'Escribe un motivo ficticio de denegación.',
            );
          }
          variables['motivo_denegacion'] = reason.trim();
        }
        port = value;
        if (n.kind == FlowKind.api) {
          final fixture = n.config['simulation_response']?.trim();
          final match = (n.config['match_variable'] ?? '').trim();
          final raw = fixture == null || fixture.isEmpty
              ? (match.isEmpty ? '{"body":{}}' : '{"body":[{}]}')
              : fixture;
          final result = value == 'Éxito' ? jsonDecode(raw) : {'ok': false};
          final found = match.isNotEmpty && value == 'Éxito'
              ? apiMatchOutcome(result, (n.config['match_path'] ?? '').trim())
              : null;
          // Same as the engine: several records or unexpected format → Error.
          if (match.isNotEmpty && found == null) port = 'Error';
          final usable = port == 'Éxito' && found != 'no';
          final path = n.config['result_path'] ?? '';
          final variable = n.config['result_variable'];
          variables[variable?.isNotEmpty == true ? variable! : 'api_result'] =
              usable && path.isNotEmpty && fixture?.isNotEmpty == true
              ? _valueAt(result, path)
              : result;
          for (final output in parseOutputMap(n.config['output_map']).entries) {
            variables[output.key] = usable
                ? optionalValueAt(result, output.value)
                : '';
          }
          if (match.isNotEmpty) variables[match] = found ?? '';
        }
      default:
        throw StateError('Este bloque no espera una respuesta.');
    }
    messages.add((
      incoming: true,
      text: n.kind == FlowKind.api || n.kind == FlowKind.review
          ? 'Resultado simulado: $port${port == value ? '' : ' (respuesta '
                          'con formato inesperado o varios registros)'}'
                '${reason.isEmpty ? '' : ' · $reason'}'
          : value,
    ));
    _next(port);
    try {
      _advance();
    } catch (_) {
      failed = true;
      rethrow;
    }
  }
}
