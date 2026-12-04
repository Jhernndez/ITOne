import 'package:flutter/material.dart';

import 'agenda_calendar.dart';
import 'agenda_repository.dart';

const _accent = Color(0xFF1264D8);
const _muted = Color(0xFF5B6B7F);
const _border = Color(0xFFE1E6EE);

const _eventHints = <String, List<String>>{
  'id': ['id', 'uuid', 'codigo', 'cita_id'],
  'start': [
    'inicio',
    'start',
    'fecha_inicio',
    'fecha_hora',
    'start_time',
    'fecha',
    'date',
  ],
  'end': ['fin', 'end', 'fecha_fin', 'end_time'],
  'title': [
    'titulo',
    'title',
    'motivo',
    'asunto',
    'subject',
    'paciente',
    'nombre',
  ],
  'filter': [
    'doctor',
    'medico',
    'profesional',
    'doctor_nombre',
    'especialista',
  ],
  'status': ['estado', 'status'],
  'detail': ['detalle', 'descripcion', 'description', 'notas', 'observaciones'],
};

const _eventLabels = <String, (String, String)>{
  'id': ('Identificador', 'Necesario para cancelar. Ej.: id'),
  'start': ('Inicio *', 'Fecha u hora de inicio. Ej.: inicio'),
  'end': ('Fin', 'Ej.: fin'),
  'title': (
    'Título',
    'Lo que se muestra en el calendario. Ej.: paciente.nombre',
  ),
  'filter': ('Doctor o responsable', 'Ej.: doctor.nombre'),
  'status': ('Estado', 'Ej.: estado'),
  'detail': ('Detalle', 'Texto adicional. Ej.: motivo'),
};

const _createLabels = <String, (String, String)>{
  'start': ('Inicio *', 'Ej.: inicio'),
  'end': ('Fin', 'Ej.: fin'),
  'title': ('Motivo o paciente', 'Ej.: motivo'),
  'filter': (
    'Doctor o responsable',
    'Recibe el valor del filtro. Ej.: doctor_id',
  ),
  'notes': ('Notas', 'Ej.: observaciones'),
};

/// Lets an administrator connect the agenda to API resources without JSON.
class AgendaSettingsDialog extends StatefulWidget {
  const AgendaSettingsDialog({
    super.key,
    required this.tenantId,
    required this.repository,
    required this.initial,
  });

  final String tenantId;
  final AgendaRepository repository;
  final AgendaApiConfig initial;

  @override
  State<AgendaSettingsDialog> createState() => _AgendaSettingsDialogState();
}

class _AgendaSettingsDialogState extends State<AgendaSettingsDialog> {
  final _c = <String, TextEditingController>{};
  List<AgendaResource>? _resources;
  String? _loadError;
  late String _eventsResource = widget.initial.eventsResourceId;
  late String _filtersResource = widget.initial.filtersResourceId;
  late String _createResource = widget.initial.createResourceId;
  late String _cancelResource = widget.initial.cancelResourceId;
  late String _dateFormat = widget.initial.dateFormat;
  late String _cancelLocation = widget.initial.cancelLocation;
  List<String> _eventPaths = const [];
  List<String> _filterPaths = const [];
  String? _eventsSample;
  String? _filtersSample;
  bool _eventsSampleOk = false;
  bool _filtersSampleOk = false;
  bool _testing = false;
  bool _saving = false;
  String? _saveError;

  TextEditingController _ctl(String key, [String value = '']) =>
      _c.putIfAbsent(key, () => TextEditingController(text: value));

  @override
  void initState() {
    super.initState();
    final config = widget.initial;
    _ctl('events.list_path', config.eventsListPath);
    _ctl('events.from', config.fromParam);
    _ctl('events.to', config.toParam);
    _ctl('events.filter', config.filterParam);
    for (final key in AgendaApiConfig.eventFieldKeys) {
      _ctl('field.$key', config.eventFields[key] ?? '');
    }
    _ctl('filters.list_path', config.filtersListPath);
    _ctl('filters.value', config.filterValueField);
    _ctl('filters.label_field', config.filterLabelField);
    _ctl(
      'filters.label',
      config.filterLabel.isEmpty ? 'Doctor' : config.filterLabel,
    );
    for (final key in AgendaApiConfig.createFieldKeys) {
      _ctl(
        'create.$key',
        config.createFields[key] ?? '',
      ).addListener(() => setState(() {}));
    }
    _ctl('cancel.id', config.cancelIdParam);
    _loadResources();
  }

  @override
  void dispose() {
    for (final controller in _c.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadResources() async {
    try {
      final resources = await widget.repository.resources(widget.tenantId);
      if (mounted) setState(() => _resources = resources);
    } catch (_) {
      if (mounted) {
        setState(() => _loadError = 'No fue posible cargar los recursos API.');
      }
    }
  }

  String _v(String key) => _c[key]!.text.trim();

  AgendaApiConfig _config() => AgendaApiConfig(
    eventsResourceId: _eventsResource,
    eventsListPath: _v('events.list_path'),
    fromParam: _v('events.from'),
    toParam: _v('events.to'),
    filterParam: _v('events.filter'),
    dateFormat: _dateFormat,
    eventFields: {
      for (final key in AgendaApiConfig.eventFieldKeys) key: _v('field.$key'),
    },
    filtersResourceId: _filtersResource,
    filtersListPath: _filtersResource.isEmpty ? '' : _v('filters.list_path'),
    filterValueField: _filtersResource.isEmpty ? '' : _v('filters.value'),
    filterLabelField: _filtersResource.isEmpty ? '' : _v('filters.label_field'),
    filterLabel: _v('filters.label'),
    createResourceId: _createResource,
    createFields: {
      for (final key in AgendaApiConfig.createFieldKeys)
        key: _createResource.isEmpty ? '' : _v('create.$key'),
    },
    cancelResourceId: _cancelResource,
    cancelIdParam: _cancelResource.isEmpty ? '' : _v('cancel.id'),
    cancelLocation: _cancelLocation,
  );

  Future<void> _testEvents() async {
    if (_eventsResource.isEmpty) return;
    setState(() {
      _testing = true;
      _eventsSample = null;
    });
    final range = agendaRange(AgendaView.month, DateTime.now());
    final query = <String, dynamic>{};
    final offset = utcOffset(DateTime.now().timeZoneOffset);
    if (_v('events.from').isNotEmpty) {
      query[_v('events.from')] = _dateFormat == 'date'
          ? isoDay(range.from)
          : '${isoDay(range.from)}T00:00:00$offset';
    }
    if (_v('events.to').isNotEmpty) {
      query[_v('events.to')] = _dateFormat == 'date'
          ? isoDay(range.to)
          : '${isoDay(range.to)}T23:59:59$offset';
    }
    try {
      final body = await widget.repository.sample(
        widget.tenantId,
        _eventsResource,
        query,
      );
      final list = sampleList(body);
      setState(() {
        if (list == null) {
          _eventsSampleOk = false;
          _eventsSample =
              'La respuesta no contiene una lista de citas. Revisa el recurso.';
          return;
        }
        _c['events.list_path']!.text = list.path;
        final first = list.items.whereType<Map>().firstOrNull;
        _eventPaths = samplePaths(first);
        for (final entry in _eventHints.entries) {
          final controller = _c['field.${entry.key}']!;
          if (controller.text.isEmpty) {
            controller.text = guessPath(_eventPaths, entry.value) ?? '';
          }
        }
        _eventsSampleOk = true;
        _eventsSample = list.items.isEmpty
            ? 'Funcionó, pero no hay citas este mes. Escribe los nombres de los '
                  'campos manualmente o prueba con un recurso que tenga datos.'
            : 'Se recibieron ${list.items.length} citas'
                  '${list.path.isEmpty ? '' : ' en «${list.path}»'}. '
                  'Revisa los campos sugeridos.';
      });
    } catch (error) {
      setState(() {
        _eventsSampleOk = false;
        _eventsSample = '$error';
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _testFilters() async {
    if (_filtersResource.isEmpty) return;
    setState(() {
      _testing = true;
      _filtersSample = null;
    });
    try {
      final body = await widget.repository.sample(
        widget.tenantId,
        _filtersResource,
        const {},
      );
      final list = sampleList(body);
      setState(() {
        if (list == null) {
          _filtersSampleOk = false;
          _filtersSample = 'La respuesta no contiene una lista.';
          return;
        }
        _c['filters.list_path']!.text = list.path;
        _filterPaths = samplePaths(list.items.whereType<Map>().firstOrNull);
        if (_c['filters.value']!.text.isEmpty) {
          _c['filters.value']!.text =
              guessPath(_filterPaths, ['id', 'codigo', 'uuid']) ?? '';
        }
        if (_c['filters.label_field']!.text.isEmpty) {
          _c['filters.label_field']!.text =
              guessPath(_filterPaths, ['nombre', 'name', 'nombres', 'label']) ??
              '';
        }
        _filtersSampleOk = true;
        _filtersSample = 'Se recibieron ${list.items.length} opciones.';
      });
    } catch (error) {
      setState(() {
        _filtersSampleOk = false;
        _filtersSample = '$error';
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    if (_eventsResource.isEmpty || _v('field.start').isEmpty) {
      setState(
        () => _saveError =
            'Elige el recurso de citas y el campo con la fecha de inicio.',
      );
      return;
    }
    if (_createResource.isNotEmpty && _v('create.start').isEmpty) {
      setState(
        () => _saveError = 'Indica el campo de inicio para crear citas.',
      );
      return;
    }
    if (_cancelResource.isNotEmpty && _v('cancel.id').isEmpty) {
      setState(
        () =>
            _saveError = 'Indica el parámetro con el identificador de la cita.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final saved = await widget.repository.saveSettings(
        widget.tenantId,
        AgendaSourceKind.api,
        _config(),
      );
      if (mounted) Navigator.of(context).pop(saved);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = '$error';
        });
      }
    }
  }

  Widget _resourcePicker({
    required Key key,
    required String label,
    required String value,
    required bool Function(AgendaResource) allow,
    required ValueChanged<String> onChanged,
    String? emptyLabel,
  }) {
    final options = (_resources ?? const <AgendaResource>[])
        .where(allow)
        .toList();
    final known = options.any((resource) => resource.id == value);
    return DropdownButtonFormField<String>(
      key: key,
      isExpanded: true,
      initialValue: known || value.isEmpty ? value : '',
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: [
        DropdownMenuItem(
          value: '',
          child: Text(emptyLabel ?? 'Elige un recurso'),
        ),
        for (final resource in options)
          DropdownMenuItem(
            value: resource.id,
            child: Text(resource.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) => setState(() => onChanged(value ?? '')),
    );
  }

  Widget _field(
    String key,
    String label,
    String help, {
    List<String> suggestions = const [],
  }) {
    return SizedBox(
      width: 220,
      child: TextField(
        key: Key('agenda-settings-$key'),
        controller: _c[key],
        decoration: InputDecoration(
          labelText: label,
          helperText: help,
          helperMaxLines: 2,
          isDense: true,
          border: const OutlineInputBorder(),
          suffixIcon: suggestions.isEmpty
              ? null
              : PopupMenuButton<String>(
                  tooltip: 'Campos recibidos',
                  icon: const Icon(Icons.list_alt, size: 18),
                  onSelected: (value) => setState(() => _c[key]!.text = value),
                  itemBuilder: (_) => [
                    for (final path in suggestions)
                      PopupMenuItem(value: path, child: Text(path)),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _section(
    String number,
    String title,
    String subtitle,
    List<Widget> children,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: const Color(0xFFE8F1FD),
                child: Text(
                  number,
                  style: const TextStyle(
                    color: _accent,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 36, top: 4, bottom: 14),
            child: Text(subtitle, style: const TextStyle(color: _muted)),
          ),
          ...children,
        ],
      ),
    );
  }

  Widget _sampleNote(String? text, bool ok) {
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.error_outline,
            size: 18,
            color: ok ? const Color(0xFF218C4E) : const Color(0xFFC62828),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }

  Widget _wrap(List<Widget> children) =>
      Wrap(spacing: 12, runSpacing: 14, children: children);

  @override
  Widget build(BuildContext context) {
    final createExample = {
      for (final key in AgendaApiConfig.createFieldKeys)
        if (_v('create.$key').isNotEmpty)
          _v('create.$key'): switch (key) {
            'start' => '"2026-12-14T09:00:00-05:00"',
            'end' => '"2026-12-14T09:30:00-05:00"',
            'title' => '"Control"',
            'filter' => '"<${_v('filters.label').toLowerCase()} elegido>"',
            _ => '"…"',
          },
    };
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 860),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Agenda desde una API externa',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Usa los recursos creados en Integraciones. Las credenciales '
                    'se quedan en el servidor; aquí solo indicas qué campos usar.',
                    style: TextStyle(color: _muted),
                  ),
                ],
              ),
            ),
            if (_resources == null && _loadError == null)
              const LinearProgressIndicator(),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                children: [
                  if (_loadError != null)
                    Text(
                      _loadError!,
                      style: const TextStyle(color: Color(0xFFC62828)),
                    ),
                  _section(
                    '1',
                    'Citas',
                    'Recurso GET que devuelve las citas de un rango de fechas. '
                        'Ej.: GET /citas?desde=2026-12-01&hasta=2026-12-31&doctor=3',
                    [
                      _resourcePicker(
                        key: const Key('agenda-settings-events-resource'),
                        label: 'Recurso que lista las citas',
                        value: _eventsResource,
                        allow: (resource) => resource.method == 'GET',
                        onChanged: (value) => _eventsResource = value,
                      ),
                      const SizedBox(height: 14),
                      _wrap([
                        _field(
                          'events.from',
                          'Parámetro fecha inicial',
                          'Ej.: desde',
                        ),
                        _field(
                          'events.to',
                          'Parámetro fecha final',
                          'Ej.: hasta',
                        ),
                        _field(
                          'events.filter',
                          'Parámetro del filtro',
                          'Opcional. Ej.: doctor',
                        ),
                      ]),
                      const SizedBox(height: 14),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'date',
                            label: Text('Solo fecha · 2026-12-14'),
                          ),
                          ButtonSegment(
                            value: 'datetime',
                            label: Text('Fecha y hora · 2026-12-14T00:00'),
                          ),
                        ],
                        selected: {_dateFormat},
                        onSelectionChanged: (value) =>
                            setState(() => _dateFormat = value.first),
                      ),
                      const SizedBox(height: 14),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          key: const Key('agenda-settings-test-events'),
                          onPressed: _eventsResource.isEmpty || _testing
                              ? null
                              : _testEvents,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Probar y detectar campos'),
                        ),
                      ),
                      _sampleNote(_eventsSample, _eventsSampleOk),
                      const SizedBox(height: 16),
                      const Text(
                        'Campos de cada cita',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 10),
                      _wrap([
                        _field(
                          'events.list_path',
                          'Lista en',
                          'Vacío si la respuesta ya es una lista. Ej.: data',
                        ),
                        for (final key in AgendaApiConfig.eventFieldKeys)
                          _field(
                            'field.$key',
                            _eventLabels[key]!.$1,
                            _eventLabels[key]!.$2,
                            suggestions: _eventPaths,
                          ),
                      ]),
                    ],
                  ),
                  _section(
                    '2',
                    'Filtro (opcional)',
                    'Recurso GET con las opciones para filtrar, por ejemplo los '
                        'doctores. El valor elegido se envía en el parámetro del filtro.',
                    [
                      _resourcePicker(
                        key: const Key('agenda-settings-filters-resource'),
                        label: 'Recurso con las opciones',
                        value: _filtersResource,
                        emptyLabel: 'Sin filtro',
                        allow: (resource) => resource.method == 'GET',
                        onChanged: (value) => _filtersResource = value,
                      ),
                      if (_filtersResource.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: _testing ? null : _testFilters,
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Probar y detectar campos'),
                          ),
                        ),
                        _sampleNote(_filtersSample, _filtersSampleOk),
                        const SizedBox(height: 14),
                        _wrap([
                          _field(
                            'filters.label',
                            'Nombre del filtro',
                            'Se muestra en la agenda. Ej.: Doctor',
                          ),
                          _field(
                            'filters.list_path',
                            'Lista en',
                            'Vacío si la respuesta ya es una lista',
                          ),
                          _field(
                            'filters.value',
                            'Valor que se envía',
                            'Ej.: id',
                            suggestions: _filterPaths,
                          ),
                          _field(
                            'filters.label_field',
                            'Texto que se muestra',
                            'Ej.: nombre',
                            suggestions: _filterPaths,
                          ),
                        ]),
                      ],
                    ],
                  ),
                  _section(
                    '3',
                    'Crear citas (opcional)',
                    'Recurso POST o PUT que registra una cita. Indica el nombre '
                        'de cada campo del cuerpo JSON.',
                    [
                      _resourcePicker(
                        key: const Key('agenda-settings-create-resource'),
                        label: 'Recurso para crear',
                        value: _createResource,
                        emptyLabel: 'No permitir crear citas',
                        allow: (resource) => resource.method != 'GET',
                        onChanged: (value) => _createResource = value,
                      ),
                      if (_createResource.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _wrap([
                          for (final key in AgendaApiConfig.createFieldKeys)
                            _field(
                              'create.$key',
                              _createLabels[key]!.$1,
                              _createLabels[key]!.$2,
                            ),
                        ]),
                        if (createExample.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF6F9FC),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Se enviará: { ${createExample.entries.map((e) => '"${e.key}": ${e.value}').join(', ')} }',
                              style: const TextStyle(fontFamily: 'monospace'),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                  _section(
                    '4',
                    'Cancelar citas (opcional)',
                    'Recurso POST, PATCH o DELETE que cancela una cita usando su '
                        'identificador.',
                    [
                      _resourcePicker(
                        key: const Key('agenda-settings-cancel-resource'),
                        label: 'Recurso para cancelar',
                        value: _cancelResource,
                        emptyLabel: 'No permitir cancelar citas',
                        allow: (resource) => resource.method != 'GET',
                        onChanged: (value) => _cancelResource = value,
                      ),
                      if (_cancelResource.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _wrap([
                          _field(
                            'cancel.id',
                            'Parámetro del identificador',
                            'Ej.: id',
                          ),
                        ]),
                        const SizedBox(height: 12),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'query',
                              label: Text('En la URL (?id=7)'),
                            ),
                            ButtonSegment(
                              value: 'body',
                              label: Text('En el cuerpo JSON'),
                            ),
                          ],
                          selected: {_cancelLocation},
                          onSelectionChanged: (value) =>
                              setState(() => _cancelLocation = value.first),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_saveError != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _saveError!,
                        style: const TextStyle(color: Color(0xFFC62828)),
                      ),
                    ),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text('Cancelar'),
                      ),
                      FilledButton(
                        key: const Key('agenda-settings-save'),
                        onPressed: _saving ? null : _save,
                        child: Text(
                          _saving ? 'Guardando…' : 'Guardar configuración',
                        ),
                      ),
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
