import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'patient_profile.dart';

class PatientChatHeader extends StatelessWidget {
  const PatientChatHeader({
    super.key,
    required this.name,
    required this.phone,
    required this.onOpenProfile,
    required this.onRefresh,
    this.onBack,
  });
  final String name;
  final String phone;
  final VoidCallback onOpenProfile;
  final VoidCallback onRefresh;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onOpenProfile,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
    leading: onBack != null
        ? BackButton(onPressed: onBack)
        : CircleAvatar(
            radius: 20,
            child: Text(
              name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
            ),
          ),
    title: Text(
      name,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
    ),
    subtitle: Text(
      phone.isEmpty ? 'WhatsApp · Ver ficha del paciente' : phone,
      style: const TextStyle(fontSize: 12),
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Ver perfil del paciente',
          onPressed: onOpenProfile,
          icon: const Icon(Icons.person_outline),
        ),
        IconButton(
          tooltip: 'Actualizar mensajes',
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
  );
}

class PatientProfilePanel extends StatefulWidget {
  const PatientProfilePanel({
    super.key,
    required this.tenantId,
    required this.conversationId,
    required this.contactName,
    required this.phone,
    required this.messages,
    required this.onClose,
    this.onSaved,
    this.repository,
  });
  final String tenantId;
  final String conversationId;
  final String contactName;
  final String phone;
  final List<Map<String, dynamic>> messages;
  final VoidCallback onClose;
  final VoidCallback? onSaved;
  final PatientProfileRepository? repository;

  @override
  State<PatientProfilePanel> createState() => _PatientProfilePanelState();
}

class _PatientProfilePanelState extends State<PatientProfilePanel> {
  late final _repository =
      widget.repository ?? PatientProfileRepository(Supabase.instance.client);
  PatientProfile? _profile;
  String? _error;
  bool _busy = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PatientProfilePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tenantId != widget.tenantId ||
        oldWidget.conversationId != widget.conversationId) {
      _profile = null;
      _error = null;
      _busy = false;
      _load();
    } else if (oldWidget.messages != widget.messages) {
      _load();
    }
  }

  Future<void> _load() async {
    if (_busy) return;
    final request = ++_request;
    try {
      final profile = await _repository.load(
        widget.tenantId,
        widget.conversationId,
      );
      if (mounted && request == _request) {
        setState(() {
          _profile = profile;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted && request == _request) {
        setState(() {
          _profile = null;
          _error = 'No se pudo consultar la ficha: $error';
        });
      }
    }
  }

  Future<void> _save(
    Map<String, String?> values, {
    String? messageId,
    int? expectedRevision,
  }) async {
    final profile = _profile;
    if (profile == null || _busy) return;
    final request = ++_request;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await _repository.save(
        widget.tenantId,
        widget.conversationId,
        values,
        expectedRevision ?? profile.revision,
        messageId: messageId,
      );
      if (mounted && request == _request) {
        setState(() => _profile = updated);
        widget.onSaved?.call();
      }
    } catch (error) {
      if (mounted && request == _request) {
        setState(
          () => _error =
              'No se pudo guardar. Actualiza la ficha antes de reintentar: $error',
        );
      }
    } finally {
      if (mounted && request == _request) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final profile = _profile;
    if (profile == null) return;
    final tenantId = widget.tenantId;
    final conversationId = widget.conversationId;
    final values = await showDialog<Map<String, String?>>(
      context: context,
      builder: (_) => _PatientEditDialog(profile: profile),
    );
    if (values != null &&
        values.isNotEmpty &&
        mounted &&
        tenantId == widget.tenantId &&
        conversationId == widget.conversationId) {
      await _save(values, expectedRevision: profile.revision);
    }
  }

  void _history() {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: SizedBox(
          width: 650,
          height: 650,
          child: Column(
            children: [
              ListTile(
                title: const Text('Historial de esta conversación'),
                trailing: IconButton(
                  tooltip: 'Cerrar historial',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: widget.messages.length,
                  itemBuilder: (_, i) {
                    final message = widget.messages[i];
                    return ListTile(
                      title: Text(
                        message['body'] as String? ?? '[Archivo adjunto]',
                      ),
                      subtitle: Text(
                        '${message['direction'] == 'inbound' ? 'Paciente' : 'Equipo / bot'} · ${message['provider_timestamp'] ?? message['created_at'] ?? ''}',
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = _profile;
    final suggestions = patientHistorySuggestions(widget.messages)
        .where((s) => (profile?.value(s.field) ?? '').isEmpty)
        .toList();
    final since = profile?.patientSince?.toLocal();
    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          ListTile(
            title: const Text(
              'Perfil del paciente',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            trailing: IconButton(
              tooltip: 'Cerrar ficha',
              onPressed: widget.onClose,
              icon: const Icon(Icons.close),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CircleAvatar(
                    radius: 30,
                    child: Text(
                      widget.contactName.isEmpty
                          ? '?'
                          : widget.contactName.substring(0, 1).toUpperCase(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    profile?.value('name') ?? widget.contactName,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(widget.phone, textAlign: TextAlign.center),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: profile == null || _busy ? null : _edit,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Editar'),
                      ),
                      IconButton(
                        tooltip: 'Actualizar ficha',
                        onPressed: _busy ? null : _load,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  if (_error != null)
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  if (profile == null && _error == null)
                    const LinearProgressIndicator(),
                  if (_busy) const LinearProgressIndicator(),
                  if (profile != null) ...[
                    for (final entry in patientFieldLabels.entries.where(
                      (e) => e.key != 'name',
                    )) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.value,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              profile.value(entry.key) ?? 'Sin registrar',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (profile.source(entry.key).isNotEmpty)
                              Text(
                                profile.source(entry.key),
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      'Primer contacto: ${since == null ? 'Sin registrar' : '${since.day}/${since.month}/${since.year}'}',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'La ficha corresponde a este contacto y número. Confirma la identidad si escribe por otra persona.',
                      style: TextStyle(fontSize: 12),
                    ),
                    if (suggestions.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        'Sugerencias del historial',
                        style: theme.textTheme.titleSmall,
                      ),
                      const Text(
                        'Revisa a quién pertenece el dato antes de confirmarlo.',
                        style: TextStyle(fontSize: 12),
                      ),
                      for (final suggestion in suggestions)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '${patientFieldLabels[suggestion.field]}: ${suggestion.value}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text('Mensaje: ${suggestion.evidence}'),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _save({
                                          suggestion.field: suggestion.value,
                                        }, messageId: suggestion.messageId),
                                  child: const Text('Confirmar dato'),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                  const SizedBox(height: 20),
                  OutlinedButton(
                    onPressed: _history,
                    child: const Text('Ver historial de conversación'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PatientEditDialog extends StatefulWidget {
  const _PatientEditDialog({required this.profile});
  final PatientProfile profile;
  @override
  State<_PatientEditDialog> createState() => _PatientEditDialogState();
}

class _PatientEditDialogState extends State<_PatientEditDialog> {
  late final _controllers = {
    for (final field in patientFieldLabels.keys)
      field: TextEditingController(text: widget.profile.value(field) ?? ''),
  };
  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Editar ficha del paciente'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Los datos personales corregidos o confirmados no se reemplazan automáticamente. Las citas pueden actualizarse con una nueva respuesta de la API.',
            ),
            for (final entry in patientFieldLabels.entries)
              if (entry.key == 'coverage' || entry.key == 'appointment_status')
                DropdownButtonFormField<String>(
                  initialValue: _controllers[entry.key]!.text.isEmpty
                      ? ''
                      : _controllers[entry.key]!.text,
                  decoration: InputDecoration(labelText: entry.value),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Sin registrar'),
                    ),
                    for (final value
                        in entry.key == 'coverage'
                            ? ['EPS', 'Particular']
                            : ['Programada', 'Cancelada'])
                      DropdownMenuItem(value: value, child: Text(value)),
                  ],
                  onChanged: (value) =>
                      _controllers[entry.key]!.text = value ?? '',
                )
              else
                TextField(
                  controller: _controllers[entry.key],
                  maxLength: 300,
                  decoration: InputDecoration(labelText: entry.value),
                ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, <String, String?>{
          for (final entry in _controllers.entries)
            if (entry.value.text.trim() !=
                (widget.profile.value(entry.key) ?? ''))
              entry.key: entry.value.text.trim().isEmpty
                  ? null
                  : entry.value.text.trim(),
        }),
        child: const Text('Guardar'),
      ),
    ],
  );
}
