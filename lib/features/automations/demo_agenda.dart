import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DemoAgenda extends StatefulWidget {
  const DemoAgenda({
    super.key,
    required this.tenantId,
    this.loadAgenda,
    this.onOpenConversation,
  });

  final String tenantId;
  final Future<Map<String, dynamic>> Function(String tenantId)? loadAgenda;
  final void Function(String accountId, String conversationId)?
  onOpenConversation;

  @override
  State<DemoAgenda> createState() => _DemoAgendaState();
}

class _DemoAgendaState extends State<DemoAgenda> {
  late Future<Map<String, dynamic>> _agenda = _load();

  Future<Map<String, dynamic>> _load() async {
    final loadAgenda = widget.loadAgenda;
    if (loadAgenda != null) return loadAgenda(widget.tenantId);
    final result = await Supabase.instance.client.rpc(
      'list_demo_agenda',
      params: {'p_tenant_id': widget.tenantId},
    );
    return Map<String, dynamic>.from(result as Map);
  }

  void _refresh() => setState(() => _agenda = _load());

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Agenda temporal de citas',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Actualizar agenda',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const Text(
            'Solo contiene datos ficticios. Los horarios se muestran en la zona horaria del dispositivo.',
          ),
          const SizedBox(height: 12),
          FutureBuilder<Map<String, dynamic>>(
            future: _agenda,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Text(
                  'No se pudo consultar la agenda: ${snapshot.error}',
                );
              }
              final data = snapshot.requireData;
              if (data['installed'] != true) {
                return const Text(
                  'Crea la demo de citas desde Automatizaciones para ver su agenda.',
                );
              }
              final appointments = (data['appointments'] as List)
                  .map((item) => Map<String, dynamic>.from(item as Map))
                  .toList();
              final healthAppointments =
                  (data['health_appointments'] as List? ?? const [])
                      .map((item) => Map<String, dynamic>.from(item as Map))
                      .toList();
              final requests = (data['health_requests'] as List? ?? const [])
                  .map((item) => Map<String, dynamic>.from(item as Map))
                  .toList();
              if (appointments.isEmpty &&
                  healthAppointments.isEmpty &&
                  requests.isEmpty) {
                return const Text('No hay horarios futuros.');
              }
              return Column(
                children: [
                  if (requests.isNotEmpty) ...[
                    const ListTile(
                      title: Text('Solicitudes pendientes del flujo de salud'),
                    ),
                    for (final request in requests)
                      ListTile(
                        leading: const Icon(Icons.pending_actions),
                        title: Text(
                          '${request['patient']} · ${request['patient_code']}',
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${request['action']}${request['notes'] == null ? '' : '\n${request['notes']}'}',
                            ),
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Chip(label: Text(request['status'] as String)),
                                if (widget.onOpenConversation != null &&
                                    request['account_id'] is String &&
                                    request['conversation_id'] is String)
                                  TextButton.icon(
                                    onPressed: () => widget.onOpenConversation!(
                                      request['account_id'] as String,
                                      request['conversation_id'] as String,
                                    ),
                                    icon: const Icon(
                                      Icons.chat_bubble_outline,
                                      size: 18,
                                    ),
                                    label: const Text('Abrir conversación'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                  if (healthAppointments.isNotEmpty) ...[
                    const ListTile(
                      title: Text('Programación del flujo de salud'),
                    ),
                    for (final appointment in healthAppointments)
                      ListTile(
                        leading: const Icon(Icons.event_note_outlined),
                        title: Text(
                          '${DateTime.parse(appointment['starts_at'] as String).toLocal().toString().substring(0, 16)} · ${appointment['kind']}',
                        ),
                        subtitle: Text(
                          '${appointment['patient']} · ${appointment['patient_code']} · ${appointment['doctor']}',
                        ),
                        trailing: Chip(
                          label: Text(appointment['status'] as String),
                        ),
                      ),
                  ],
                  if (appointments.isNotEmpty &&
                      (healthAppointments.isNotEmpty || requests.isNotEmpty))
                    const ListTile(title: Text('Agenda simple anterior')),
                  for (final appointment in appointments)
                    ListTile(
                      leading: const Icon(Icons.calendar_today_outlined),
                      title: Text(
                        '${DateTime.parse(appointment['starts_at'] as String).toLocal().toString().substring(0, 16)} · ${appointment['doctor']}',
                      ),
                      subtitle: Text(
                        appointment['patient'] == null
                            ? 'Disponible'
                            : '${appointment['patient']} · ${appointment['patient_code']}',
                      ),
                      trailing: Chip(
                        label: Text(appointment['status'] as String),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
