import 'dart:convert';

import 'flow_graph.dart';

FlowGraph healthAppointmentTemplate(Map<String, String> resources) {
  const valuation = 'Agendar valoración';
  const therapy = 'Continuar terapias';
  const management = 'Cancelar/reprogramar';
  final nodes = <FlowNode>[];
  final edges = <FlowEdge>[];
  void node(
    String id,
    FlowKind kind,
    Map<String, String> config,
    int column,
    int row,
  ) {
    nodes.add(
      FlowNode(
        id,
        kind,
        x: (80 + column * 380).toDouble(),
        y: (80 + row * 300).toDouble(),
        config: config,
      ),
    );
  }

  void link(String from, String port, String to) =>
      edges.add(FlowEdge(from, port, to));
  void text(String id, String message, int column, int row) =>
      node(id, FlowKind.text, {'text': message}, column, row);
  void condition(
    String id,
    String variable,
    String equals,
    int column,
    int row,
  ) => node(
    id,
    FlowKind.condition,
    {'variable': variable, 'equals': equals},
    column,
    row,
  );
  void options(
    String id,
    String message,
    String variable,
    List<String> choices,
    int column,
    int row, {
    bool confirmationTimeout = false,
  }) => node(
    id,
    FlowKind.options,
    {
      'text': message,
      'variable': variable,
      'options': choices.join('|'),
      'patient_field': 'none',
      if (confirmationTimeout) 'inactivity_review': 'business_30m',
      if (confirmationTimeout) 'timeout_review_node': 'pending_review',
    },
    column,
    row,
  );
  void api(
    String id,
    String operation,
    String variable,
    Map<String, dynamic> body,
    int column,
    int row, {
    String? resultPath,
    Map<String, String> capture = const {},
    String simulation = '{"body":{}}',
  }) {
    final resource = resources[operation];
    if (resource == null) throw ArgumentError('Falta el recurso $operation');
    node(
      id,
      FlowKind.api,
      {
        'title': 'Agenda temporal: $operation',
        'resource_id': resource,
        'body': jsonEncode({
          'cedula': '{{cedula}}',
          'eps': '{{eps_declarada}}',
          if (operation != 'consultar' && operation != 'crear')
            'solicitud_id': '{{solicitud.body.solicitud_id}}',
          ...body,
        }),
        'query': '{}',
        'result_variable': variable,
        'result_path': ?resultPath,
        'simulation_response': simulation,
        ...capture,
      },
      column,
      row,
    );
    link(id, 'Error', 'error');
  }

  node(
    'start',
    FlowKind.start,
    {
      'audio_message': 'Señor usuario, favor abstenerse de enviar mensajes de audio. Este canal maneja texto y la foto solicitada de la orden médica. Gracias por tu comprensión.',
    },
    3,
    0,
  );
  text(
    'welcome',
    '¡Bienvenido a Sana@ Centros de Terapia!\n'
        'Agenda temporal para pruebas: usa únicamente identificaciones DEMO-001 a DEMO-009 y datos/órdenes ficticios. No es una agenda clínica real.\n'
        'Atención por WhatsApp: lunes a viernes de 7:00 a. m. a 5:00 p. m. '
        'Terapias: lunes a viernes de 6:00 a. m. a 8:00 p. m. y sábados de 6:00 a. m. a 2:00 p. m.\n'
        'Este canal maneja texto y la foto solicitada de la orden; evita los mensajes de audio.',
    3,
    1,
  );
  node(
    'eps',
    FlowKind.question,
    {
      'text': 'Indica de qué EPS vienes o escribe Particular. Por ahora puedes probar Sanitas, EPS Ejemplo o Particular.',
      'variable': 'eps_declarada',
      'patient_field': 'none',
    },
    3,
    2,
  );
  options(
    'menu',
    'Selecciona una de las siguientes opciones:',
    'accion',
    [valuation, therapy, management],
    3,
    3,
  );
  node(
    'document',
    FlowKind.question,
    {
      'text': 'Ingresa tu documento sin puntos ni comas. Para estas pruebas usa DEMO-001 a DEMO-009; no envíes documentos reales.',
      'variable': 'cedula',
      'patient_field': 'document',
    },
    3,
    4,
  );
  api(
    'lookup',
    'consultar',
    'ruta',
    {'accion': '{{accion}}'},
    3,
    5,
    resultPath: 'body.ruta',
    capture: {
      'patient_name_path': 'body.paciente',
      'patient_eps_path': 'body.eps',
      'patient_coverage_path': 'body.tipo_atencion',
    },
    simulation: '{"body":{"ruta":"continuar","paciente":"Ana Ejemplo","eps":"Sanitas","tipo_atencion":"EPS"}}',
  );
  condition('home_check', 'ruta', 'domiciliaria', 3, 6);
  text(
    'home',
    'Tu orden es para atención domiciliaria. Escribe al WhatsApp 316-4739124 o 304-5542673 para iniciar el trámite.',
    0,
    7,
  );
  condition('expired_check', 'ruta', 'orden_vencida', 3, 7);
  text(
    'expired',
    'Han transcurrido más de 30 días desde tu última sesión registrada en la agenda temporal. Contacta a tu EPS para tramitar una orden nueva. Un agente puede revisar tu caso.',
    1,
    8,
  );
  condition('uap_check', 'ruta', 'otra_uap', 3, 8);
  text(
    'uap',
    'En el registro temporal figuras adscrito a una unidad diferente a Calle 80 o Suba. Comunícate con tu EPS para que te direccionen al prestador correspondiente.',
    0,
    9,
  );
  api(
    'create',
    'crear',
    'solicitud',
    {'accion': '{{accion}}', 'conversation_id': '{{conversation_id}}'},
    3,
    9,
    simulation:
        '{"body":{"solicitud_id":"00000000-0000-0000-0000-000000000001"}}',
  );
  condition('manage_check', 'accion', management, 3, 10);
  condition('valuation_check', 'accion', valuation, 3, 11);
  node(
    'details',
    FlowKind.question,
    {
      'text': 'Para revisar tu valoración, escribe en un solo mensaje estos datos ficticios: nombre completo, tipo de documento, teléfono, dirección y barrio, fecha de nacimiento, y nombre/teléfono/parentesco del contacto de emergencia. Máximo 1000 caracteres.',
      'variable': 'datos_paciente',
      'patient_field': 'none',
    },
    2,
    12,
  );
  api(
    'save_details',
    'datos',
    'datos_guardados',
    {'datos': '{{datos_paciente}}'},
    2,
    13,
  );
  text(
    'order_photo',
    'Adjunta una FOTO COMPLETA de la orden médica ficticia, en orientación vertical y legible. No envíes PDF. '
        'Tu solicitud queda pendiente de validación humana; el equipo revisará la foto y los datos antes de continuar. No se ha reservado ninguna cita.',
    2,
    14,
  );
  node(
    'order_review',
    FlowKind.review,
    {'title': 'Revisar foto de orden y datos del paciente en el chat'},
    2,
    15,
  );
  api('validate_order', 'validar-orden', 'orden', {}, 2, 16);
  options(
    'day',
    '¿Qué días prefieres para la atención?',
    'dia',
    ['Lunes a viernes', 'Sábado'],
    3,
    17,
  );
  condition('saturday_valuation', 'accion', valuation, 1, 19);
  options(
    'saturday_offer',
    'No hay valoraciones disponibles para el sábado. Podemos ofrecer valoración de lunes a viernes y terapias los sábados. ¿Aceptas o prefieres esperar agenda de valoración el sábado?',
    'respuesta_sabado',
    ['Sí, confirmo', 'Espero el sábado'],
    0,
    20,
  );
  options(
    'saturday_band',
    'Para los días sábado, selecciona una franja. Si aceptaste valoración entre semana, la valoración se buscará de lunes a viernes y las terapias el sábado.',
    'franja',
    ['6:00 a 10:00', '10:00 a 14:00'],
    1,
    21,
  );
  api('wait', 'espera', 'espera', {}, 0, 21);
  text(
    'wait_message',
    'Tu solicitud queda en lista de espera para valoración el sábado. El equipo te contactará cuando haya agenda. '
        'No se ha reservado ninguna cita. Fuera de la ventana de WhatsApp se requiere una plantilla aprobada para retomar el contacto.',
    0,
    22,
  );
  node(
    'wait_review',
    FlowKind.review,
    {
      'title': 'Lista de espera sábado: contactar manualmente con agenda y plantilla si corresponde',
    },
    0,
    23,
  );
  options(
    'band',
    'Selecciona la franja de atención. Los cupos se consultan en la agenda temporal; una preferencia no garantiza disponibilidad.',
    'franja',
    ['6:00 a 10:00', '10:00 a 13:00', '13:00 a 17:00', '17:00 a 20:00'],
    3,
    20,
  );
  api(
    'prebook',
    'preagendar',
    'programacion',
    {
      'dia': '{{dia}}',
      'franja': '{{franja}}',
      'acepta_valoracion_entre_semana': true,
    },
    3,
    21,
    simulation: '{"body":{"resumen":"2030-01-07 08:00 - terapia - Profesional Ejemplo","estado":"Preagendada"}}',
  );
  options(
    'confirmation',
    'Verifica tus datos y esta programación PREAGENDADA de prueba:\n{{programacion.body.resumen}}\n'
        'Solo las citas en estado Activa se consideran confirmadas. ¿Qué deseas hacer?',
    'confirmacion',
    ['Sí, confirmo todo', 'No confirmo ninguna', 'Modificar una cita'],
    3,
    22,
    confirmationTimeout: true,
  );
  api(
    'confirm',
    'confirmar',
    'confirmada',
    {'confirmado': true},
    3,
    23,
    capture: {
      'patient_last_appointment_path': 'body.horario',
      'patient_professional_path': 'body.profesional',
      'patient_appointment_status': 'Programada',
    },
    simulation: '{"body":{"resumen":"2030-01-07 08:00 - terapia","recomendaciones":"Recomendaciones de ejemplo","horario":"2030-01-07 08:00","profesional":"Profesional Ejemplo"}}',
  );
  text(
    'confirmed',
    'Programación confirmada en la agenda temporal, no en una IPS real:\n{{confirmada.body.resumen}}\n\n{{confirmada.body.recomendaciones}}',
    3,
    24,
  );
  node(
    'adjustment',
    FlowKind.question,
    {
      'text': 'Indica la fecha y hora de la cita preagendada que deseas modificar y el ajuste solicitado. No se cancelará automáticamente.',
      'variable': 'ajuste',
      'patient_field': 'none',
    },
    5,
    23,
  );
  api(
    'adjust',
    'observar',
    'observacion',
    {'observacion': '{{ajuste}}'},
    5,
    24,
  );
  api(
    'not_confirmed',
    'observar',
    'observacion',
    {'observacion': 'El paciente no confirma la programación'},
    5,
    25,
  );
  text(
    'pending',
    'La programación queda pendiente de revisión humana. No hemos confirmado ni cancelado citas automáticamente. Un agente revisará contigo la solicitud.',
    5,
    26,
  );
  node(
    'pending_review',
    FlowKind.review,
    {
      'title': 'Revisar falta de confirmación o ajuste; no confirmar/cancelar sin decisión del paciente',
    },
    5,
    27,
  );
  api(
    'appointments',
    'citas',
    'citas',
    {},
    6,
    11,
    simulation: '{"body":{"resumen":"1. 2030-01-07 08:00 - terapia"}}',
  );
  node(
    'appointment_number',
    FlowKind.question,
    {
      'text':
          'Estas son tus citas ACTIVAS en este proceso temporal:\n{{citas.body.resumen}}\n'
          'Escribe el número de la cita que quieres cancelar o reprogramar. Solo se modificará la cita seleccionada.',
      'variable': 'cita_elegida',
      'patient_field': 'none',
    },
    6,
    12,
  );
  api(
    'select',
    'seleccionar',
    'seleccionada',
    {'seleccion': '{{cita_elegida}}'},
    6,
    13,
  );
  options(
    'manage_action',
    '¿Qué deseas hacer con la cita seleccionada?',
    'gestion',
    ['Cancelar esta cita', 'Reprogramar esta cita'],
    6,
    14,
  );
  options(
    'cancel_confirmation',
    '¿Confirmas la cancelación de la cita seleccionada? Se validarán las 4 horas de anticipación y el horario de atención.',
    'cancelar',
    ['Sí, cancelar', 'No, conservar'],
    7,
    15,
  );
  api(
    'cancel',
    'cancelar',
    'cancelacion',
    {'confirmado': true},
    7,
    16,
    capture: {
      'patient_last_appointment_path': 'body.horario',
      'patient_professional_path': 'body.profesional',
      'patient_appointment_status_path': 'body.estado',
    },
    simulation: '{"body":{"mensaje":"Cita cancelada únicamente en la agenda temporal","horario":"2030-01-07 08:00","profesional":"Profesional Ejemplo","estado":"Cancelada"}}',
  );
  text(
    'cancelled',
    '{{cancelacion.body.mensaje}} Las demás citas activas no cambian. Para reprogramar, inicia una nueva solicitud y selecciona Reprogramar esta cita.',
    7,
    17,
  );
  text(
    'error',
    'No pudimos completar la operación en la agenda temporal. No tomes este mensaje como confirmación de reserva o cancelación. '
        'La solicitud pasa a validación humana para revisar el motivo en el sistema y la conversación.',
    9,
    20,
  );
  node(
    'error_review',
    FlowKind.review,
    {
      'title': 'Revisar integración, documento/EPS, cupos o restricciones; no repetir escrituras inciertas',
    },
    9,
    21,
  );
  text(
    'denied',
    'El equipo solicita revisión adicional. Motivo: {{motivo_denegacion}}. Continuaremos contigo mediante atención humana.',
    8,
    24,
  );
  node('human', FlowKind.handoff, {}, 8, 28);
  text(
    'bye',
    'Para Sana@ Centros de Terapia es un gusto atenderte. Dirección: Avenida Calle 80 89ª-40, locales 304-247-248-241. '
        'PBX (601)3906389. WhatsApp ambulatorio: 317-4028361. Correo: recepcion@sana-terapia.com. ¡Que tengas buen día!',
    3,
    28,
  );
  node('end', FlowKind.end, {}, 3, 29);

  link('start', 'Siguiente', 'welcome');
  link('welcome', 'Siguiente', 'eps');
  link('eps', 'Siguiente', 'menu');
  link('menu', valuation, 'document');
  link('menu', therapy, 'document');
  link('menu', management, 'document');
  link('document', 'Siguiente', 'lookup');
  link('lookup', 'Éxito', 'home_check');
  link('home_check', 'Sí', 'home');
  link('home_check', 'No', 'expired_check');
  link('expired_check', 'Sí', 'expired');
  link('expired_check', 'No', 'uap_check');
  link('uap_check', 'Sí', 'uap');
  link('uap_check', 'No', 'create');
  for (final id in ['home', 'expired', 'uap']) {
    link(id, 'Siguiente', 'bye');
  }
  link('create', 'Éxito', 'manage_check');
  link('manage_check', 'Sí', 'appointments');
  link('manage_check', 'No', 'valuation_check');
  link('valuation_check', 'Sí', 'details');
  link('valuation_check', 'No', 'day');
  link('details', 'Siguiente', 'save_details');
  link('save_details', 'Éxito', 'order_photo');
  link('order_photo', 'Siguiente', 'order_review');
  link('order_review', 'Aprobada', 'validate_order');
  link('order_review', 'Denegada', 'denied');
  link('validate_order', 'Éxito', 'day');
  link('day', 'Lunes a viernes', 'band');
  link('day', 'Sábado', 'saturday_valuation');
  link('saturday_valuation', 'Sí', 'saturday_offer');
  link('saturday_valuation', 'No', 'saturday_band');
  link('saturday_offer', 'Sí, confirmo', 'saturday_band');
  link('saturday_offer', 'Espero el sábado', 'wait');
  link('wait', 'Éxito', 'wait_message');
  link('wait_message', 'Siguiente', 'wait_review');
  link('band', '6:00 a 10:00', 'prebook');
  link('band', '10:00 a 13:00', 'prebook');
  link('band', '13:00 a 17:00', 'prebook');
  link('band', '17:00 a 20:00', 'prebook');
  link('saturday_band', '6:00 a 10:00', 'prebook');
  link('saturday_band', '10:00 a 14:00', 'prebook');
  link('prebook', 'Éxito', 'confirmation');
  link('confirmation', 'Sí, confirmo todo', 'confirm');
  link('confirmation', 'No confirmo ninguna', 'not_confirmed');
  link('confirmation', 'Modificar una cita', 'adjustment');
  link('confirm', 'Éxito', 'confirmed');
  link('confirmed', 'Siguiente', 'bye');
  link('adjustment', 'Siguiente', 'adjust');
  link('adjust', 'Éxito', 'pending');
  link('not_confirmed', 'Éxito', 'pending');
  link('pending', 'Siguiente', 'pending_review');
  link('appointments', 'Éxito', 'appointment_number');
  link('appointment_number', 'Siguiente', 'select');
  link('select', 'Éxito', 'manage_action');
  link('manage_action', 'Cancelar esta cita', 'cancel_confirmation');
  link('manage_action', 'Reprogramar esta cita', 'day');
  link('cancel_confirmation', 'Sí, cancelar', 'cancel');
  link('cancel_confirmation', 'No, conservar', 'bye');
  link('cancel', 'Éxito', 'cancelled');
  link('cancelled', 'Siguiente', 'bye');
  link('error', 'Siguiente', 'error_review');
  for (final id in ['wait_review', 'pending_review', 'error_review']) {
    link(id, 'Aprobada', 'human');
    link(id, 'Denegada', 'denied');
  }
  link('denied', 'Siguiente', 'human');
  link('bye', 'Siguiente', 'end');
  return FlowGraph(nodes, edges);
}
