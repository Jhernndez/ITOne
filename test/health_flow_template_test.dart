import 'package:flutter_test/flutter_test.dart';
import 'package:itone/features/automations/flow_graph.dart';
import 'package:itone/features/automations/health_flow_template.dart';

Map<String, String> _resources() => {
  for (final (i, op) in [
    'consultar',
    'crear',
    'datos',
    'validar-orden',
    'citas',
    'seleccionar',
    'preagendar',
    'confirmar',
    'cancelar',
    'espera',
    'observar',
  ].indexed)
    op: '10000000-0000-0000-0000-${(i + 1).toString().padLeft(12, '0')}',
};

FlowRun _start({
  String action = 'Agendar valoración',
  String route = 'continuar',
}) {
  final graph = healthAppointmentTemplate(_resources());
  graph.node('lookup').config['simulation_response'] =
      '{"body":{"ruta":"$route"}}';
  final run = FlowRun(graph);
  run.answer('Sanitas');
  run.answer(action);
  run.answer('DEMO-001');
  run.answer('Éxito');
  return run;
}

void main() {
  test('document flow validates within platform limits with all branches connected', () {
    final graph = healthAppointmentTemplate(_resources());
    expect(graph.validate(), isEmpty);
    expect(graph.nodes.length, lessThanOrEqualTo(60));
    for (final node in graph.nodes) {
      for (final value in node.config.values) {
        expect(value.length, lessThanOrEqualTo(1000), reason: node.id);
      }
    }
  });

  test('valuation waits for order review, prebooks and only confirms after patient consent', () {
    final run = _start();
    expect(run.waiting.id, 'create');
    run.answer('Éxito');
    run.answer('Datos ficticios');
    run.answer('Éxito');
    expect(run.waiting.id, 'order_review');
    expect(run.messages.any((m) => m.text.contains('FOTO COMPLETA')), isTrue);
    run.answer('Aprobada');
    run.answer('Éxito');
    run.answer('Lunes a viernes');
    run.answer('6:00 a 10:00');
    expect(run.waiting.id, 'prebook');
    run.answer('Éxito');
    expect(run.waiting.id, 'confirmation');
    run.answer('Sí, confirmo todo');
    expect(run.waiting.id, 'confirm');
    run.answer('Éxito');
    expect(run.finished, isTrue);
  });

  test('Saturday waitlist and non-confirmation require humans without automatic cancellation', () {
    final waiting = _start();
    waiting.answer('Éxito');
    waiting.answer('Datos ficticios');
    waiting.answer('Éxito');
    waiting.answer('Aprobada');
    waiting.answer('Éxito');
    waiting.answer('Sábado');
    waiting.answer('Espero el sábado');
    expect(waiting.waiting.id, 'wait');
    waiting.answer('Éxito');
    expect(waiting.waiting.id, 'wait_review');
    waiting.answer('Aprobada');
    expect(waiting.finished, isTrue);
    expect(
      waiting.trace.any((line) => line.contains('Agenda temporal: confirmar')),
      isFalse,
    );
    final saturday = _start(action: 'Continuar terapias');
    saturday.answer('Éxito');
    saturday.answer('Sábado');
    expect(saturday.waiting.id, 'saturday_band');
    expect(saturday.waiting.ports, ['6:00 a 10:00', '10:00 a 14:00']);

    final unconfirmed = _start(action: 'Continuar terapias');
    unconfirmed.answer('Éxito');
    unconfirmed.answer('Lunes a viernes');
    unconfirmed.answer('6:00 a 10:00');
    unconfirmed.answer('Éxito');
    unconfirmed.answer('No confirmo ninguna');
    expect(unconfirmed.waiting.id, 'not_confirmed');
    unconfirmed.answer('Éxito');
    expect(unconfirmed.waiting.id, 'pending_review');
  });

  test('routing rules stop before creating requests; management selects exactly one active appointment', () {
    for (final route in ['domiciliaria', 'orden_vencida', 'otra_uap']) {
      final run = _start(route: route);
      expect(run.finished, isTrue);
      expect(
        run.trace.any((line) => line.contains('Agenda temporal: crear')),
        isFalse,
      );
    }
    final manage = _start(action: 'Cancelar/reprogramar');
    manage.answer('Éxito');
    expect(manage.waiting.id, 'appointments');
    manage.answer('Éxito');
    manage.answer('2');
    manage.answer('Éxito');
    manage.answer('Cancelar esta cita');
    expect(manage.waiting.id, 'cancel_confirmation');
    manage.answer('No, conservar');
    expect(manage.finished, isTrue);
    expect(
      manage.trace.any((line) => line.contains('Agenda temporal: cancelar')),
      isFalse,
    );
  });
}
