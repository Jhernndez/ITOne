import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'agenda_calendar.dart';
import 'agenda_repository.dart';
import 'agenda_settings_dialog.dart';

const _accent = Color(0xFF1264D8);
const _muted = Color(0xFF5B6B7F);
const _border = Color(0xFFE1E6EE);
const _todayFill = Color(0xFFEAF1FF);
const _palette = [
  Color(0xFF1264D8),
  Color(0xFF159DB5),
  Color(0xFF218C4E),
  Color(0xFF8E44AD),
  Color(0xFFB26A00),
  Color(0xFFC2185B),
];

Color _eventColor(AgendaEvent event) {
  if (event.cancelled) return const Color(0xFF9AA5B1);
  if (event.filter.isEmpty) return _accent;
  return _palette[event.filter.codeUnits.fold<int>(0, (a, b) => a + b) %
      _palette.length];
}

/// Calendar for the tenant agenda. The calendar is always visible; the data
/// source is chosen by the tenant administrator.
class AgendaPage extends StatefulWidget {
  const AgendaPage({
    super.key,
    required this.tenantId,
    required this.canConfigure,
    this.repository,
    this.today,
  });

  final String tenantId;
  final bool canConfigure;
  final AgendaRepository? repository;
  final DateTime? today;

  @override
  State<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends State<AgendaPage> {
  late final AgendaRepository _repository =
      widget.repository ?? AgendaRepository(Supabase.instance.client);
  late final DateTime _today = dateOnly(widget.today ?? DateTime.now());
  late DateTime _anchor = _today;
  AgendaView _view = AgendaView.week;
  AgendaSettings? _settings;
  String? _settingsError;
  List<AgendaFilterOption> _filters = const [];
  String _filter = '';
  AgendaEventsPage _page = const AgendaEventsPage([]);
  bool _loading = false;
  String? _eventsError;
  int _request = 0;
  int _sourceVersion = 0;

  AgendaApiConfig get _config =>
      _settings?.config ?? AgendaApiConfig.fromJson(null);
  bool get _apiReady =>
      _settings?.kind == AgendaSourceKind.api && _config.canList;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final settings = await _repository.settings(widget.tenantId);
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _settingsError = null;
      });
      await _reloadSource();
    } catch (_) {
      if (mounted) {
        setState(() {
          _settings = AgendaSettings.fromJson(null);
          _settingsError = 'No fue posible leer la configuración de la agenda.';
        });
      }
    }
  }

  Future<void> _reloadSource() async {
    setState(() {
      _filters = const [];
      _filter = '';
      _page = const AgendaEventsPage([]);
      _eventsError = null;
    });
    if (!_apiReady) return;
    if (_config.hasFilters) {
      _repository
          .filters(widget.tenantId)
          .then((filters) {
            if (mounted) setState(() => _filters = filters);
          })
          .catchError((Object error) {
            if (mounted) {
              setState(
                () => _eventsError =
                    'No se pudo cargar ${_config.filterName.toLowerCase()}: $error',
              );
            }
          });
    }
    await _loadEvents();
  }

  Future<void> _loadEvents() async {
    if (!_apiReady) return;
    final request = ++_request;
    final range = agendaRange(_view, _anchor);
    setState(() {
      _loading = true;
      _eventsError = null;
    });
    try {
      final page = await _repository.events(
        widget.tenantId,
        from: range.from,
        to: range.to,
        filter: _filter,
      );
      if (!mounted || request != _request) return;
      setState(() => _page = page);
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _page = const AgendaEventsPage([]);
        _eventsError = '$error';
      });
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  void _navigate({AgendaView? view, DateTime? anchor}) {
    setState(() {
      _view = view ?? _view;
      _anchor = anchor ?? _anchor;
      _page = const AgendaEventsPage([]);
    });
    _loadEvents();
  }

  Future<void> _changeSource(AgendaSourceKind kind) async {
    final settings = _settings;
    if (settings == null || kind == settings.kind) return;
    try {
      if (kind == AgendaSourceKind.api && !settings.config.canList) {
        await _openSettings();
        return;
      }
      await _repository.saveSettings(widget.tenantId, kind, settings.config);
      setState(
        () => _settings = AgendaSettings(kind: kind, config: settings.config),
      );
      await _reloadSource();
    } catch (error) {
      if (mounted) _snack('$error');
    } finally {
      if (mounted) setState(() => _sourceVersion++);
    }
  }

  Future<void> _openSettings() async {
    final saved = await showDialog<AgendaApiConfig>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AgendaSettingsDialog(
        tenantId: widget.tenantId,
        repository: _repository,
        initial: _config,
      ),
    );
    if (saved == null || !mounted) return;
    setState(
      () =>
          _settings = AgendaSettings(kind: AgendaSourceKind.api, config: saved),
    );
    _snack('Configuración de la agenda guardada');
    await _reloadSource();
  }

  void _snack(String message) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(message)));

  Future<void> _newAppointment([DateTime? day]) async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _NewAppointmentDialog(
        tenantId: widget.tenantId,
        repository: _repository,
        config: _config,
        filters: _filters,
        initialFilter: _filter,
        day: day ?? (_view == AgendaView.week ? _today : _anchor),
      ),
    );
    if (created == true && mounted) {
      _snack('Cita enviada a la API');
    }
    if (created != null) await _loadEvents();
  }

  Future<void> _showEvent(AgendaEvent event) async {
    // One key per open dialog so manual retries can be deduplicated upstream.
    final cancelKey = newIdempotencyKey();
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _EventDialog(
        event: event,
        filterName: _config.filterName,
        canCancel: _config.canCancel,
        onCancel: () => _repository.cancelEvent(
          widget.tenantId,
          idempotencyKey: cancelKey,
          eventId: event.id,
        ),
      ),
    );
    if (changed == true) await _loadEvents();
  }

  Future<void> _showDay(DateTime day, List<AgendaEvent> events) async {
    final action = await showDialog<Object>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(formatLongDay(day)),
        content: SizedBox(
          width: 460,
          child: events.isEmpty
              ? const Text('No hay citas este día.')
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final event in events)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _EventTile(
                          event: event,
                          onTap: () => Navigator.pop(context, event),
                        ),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
          if (_apiReady && _config.canCreate)
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, 'new'),
              icon: const Icon(Icons.add),
              label: const Text('Nueva cita'),
            ),
        ],
      ),
    );
    if (!mounted) return;
    if (action is AgendaEvent) await _showEvent(action);
    if (action == 'new') await _newAppointment(day);
  }

  @override
  Widget build(BuildContext context) {
    final byDay = eventsByDay(_page.events);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sourceBar(),
        const SizedBox(height: 12),
        ..._notices(),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: _border),
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _navigationBar(),
              SizedBox(
                height: 3,
                child: _loading ? const LinearProgressIndicator() : null,
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: switch (_view) {
                  AgendaView.week => _WeekView(
                    from: agendaRange(_view, _anchor).from,
                    today: _today,
                    byDay: byDay,
                    onEvent: _showEvent,
                    onDay: (day) => _showDay(day, byDay[day] ?? const []),
                  ),
                  AgendaView.month => _MonthView(
                    anchor: _anchor,
                    today: _today,
                    byDay: byDay,
                    onDay: (day) => _showDay(day, byDay[day] ?? const []),
                  ),
                  AgendaView.year => _YearView(
                    year: _anchor.year,
                    today: _today,
                    byDay: byDay,
                    onMonth: (month) => _navigate(
                      view: AgendaView.month,
                      anchor: DateTime(_anchor.year, month),
                    ),
                    onDay: (day) => _showDay(day, byDay[day] ?? const []),
                  ),
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sourceBar() {
    final settings = _settings;
    final kind = settings?.kind ?? AgendaSourceKind.none;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: _border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            KeyedSubtree(
              key: const Key('agenda-source'),
              child: SizedBox(
                width: 280,
                child: DropdownButtonFormField<AgendaSourceKind>(
                  key: ValueKey('source-${kind.name}-$_sourceVersion'),
                  isExpanded: true,
                  initialValue: kind,
                  decoration: const InputDecoration(
                    labelText: 'Origen de la agenda',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: AgendaSourceKind.none,
                      child: Text('Sin origen'),
                    ),
                    DropdownMenuItem(
                      value: AgendaSourceKind.api,
                      child: Text('API externa'),
                    ),
                    DropdownMenuItem(
                      value: AgendaSourceKind.outlook,
                      enabled: false,
                      child: Text('Outlook / Microsoft 365 · próximamente'),
                    ),
                    DropdownMenuItem(
                      value: AgendaSourceKind.google,
                      enabled: false,
                      child: Text('Google Calendar · próximamente'),
                    ),
                  ],
                  onChanged: widget.canConfigure && settings != null
                      ? (value) {
                          if (value != null) _changeSource(value);
                        }
                      : null,
                ),
              ),
            ),
            if (widget.canConfigure && kind == AgendaSourceKind.api)
              OutlinedButton.icon(
                key: const Key('agenda-configure'),
                onPressed: _openSettings,
                icon: const Icon(Icons.tune),
                label: const Text('Configurar API'),
              ),
            if (_apiReady && _config.hasFilters)
              SizedBox(
                width: 260,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('agenda-filter-$_filter-${_filters.length}'),
                  isExpanded: true,
                  initialValue: _filter,
                  decoration: InputDecoration(
                    labelText: _config.filterName,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Todos')),
                    for (final option in _filters)
                      DropdownMenuItem(
                        value: option.value,
                        child: Text(
                          option.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    setState(() => _filter = value ?? '');
                    _loadEvents();
                  },
                ),
              ),
            if (_apiReady && _config.canCreate)
              FilledButton.icon(
                key: const Key('agenda-new'),
                onPressed: () => _newAppointment(),
                icon: const Icon(Icons.add),
                label: const Text('Nueva cita'),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _notices() {
    final settings = _settings;
    final notices = <(IconData, String, bool)>[];
    if (_settingsError != null) {
      notices.add((Icons.error_outline, _settingsError!, true));
    } else if (settings == null) {
      return const [LinearProgressIndicator(), SizedBox(height: 12)];
    } else if (settings.kind == AgendaSourceKind.none) {
      notices.add((
        Icons.info_outline,
        widget.canConfigure
            ? 'Elige el origen de la agenda para ver las citas. El calendario '
                  'queda disponible mientras tanto.'
            : 'Un administrador debe elegir el origen de la agenda.',
        false,
      ));
    } else if (settings.kind == AgendaSourceKind.outlook ||
        settings.kind == AgendaSourceKind.google) {
      notices.add((
        Icons.link_off,
        'La conexión con '
            '${settings.kind == AgendaSourceKind.outlook ? 'Outlook' : 'Google Calendar'}'
            ' aún no está habilitada.',
        true,
      ));
    } else if (!_config.canList) {
      notices.add((
        Icons.tune,
        widget.canConfigure
            ? 'Configura qué recurso API lista las citas.'
            : 'Un administrador debe terminar la configuración de la API.',
        false,
      ));
    }
    if (_eventsError != null) {
      notices.add((Icons.error_outline, _eventsError!, true));
    }
    if (_page.truncated) {
      notices.add((
        Icons.warning_amber,
        'Se muestran solo las primeras 500 citas. Usa un filtro o una vista más corta.',
        false,
      ));
    }
    if (_page.skipped > 0) {
      notices.add((
        Icons.warning_amber,
        '${_page.skipped} citas no tienen una fecha de inicio válida y no se muestran.',
        false,
      ));
    }
    return [
      for (final (icon, text, error) in notices)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: error ? const Color(0xFFFDECEC) : const Color(0xFFE8F1FD),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: error ? const Color(0xFFC62828) : _accent,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(text)),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _navigationBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const Key('agenda-prev'),
                tooltip: 'Anterior',
                onPressed: () =>
                    _navigate(anchor: shiftAnchor(_view, _anchor, -1)),
                icon: const Icon(Icons.chevron_left),
              ),
              OutlinedButton(
                key: const Key('agenda-today'),
                onPressed: () => _navigate(anchor: _today),
                child: const Text('Hoy'),
              ),
              IconButton(
                key: const Key('agenda-next'),
                tooltip: 'Siguiente',
                onPressed: () =>
                    _navigate(anchor: shiftAnchor(_view, _anchor, 1)),
                icon: const Icon(Icons.chevron_right),
              ),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: _apiReady && !_loading ? _loadEvents : null,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              agendaTitle(_view, _anchor),
              key: const Key('agenda-title'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          SegmentedButton<AgendaView>(
            key: const Key('agenda-view'),
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: AgendaView.week, label: Text('Semana')),
              ButtonSegment(value: AgendaView.month, label: Text('Mes')),
              ButtonSegment(value: AgendaView.year, label: Text('Año')),
            ],
            selected: {_view},
            onSelectionChanged: (value) => _navigate(view: value.first),
          ),
        ],
      ),
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.event,
    required this.onTap,
    this.compact = false,
  });

  final AgendaEvent event;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = _eventColor(event);
    final strike = event.cancelled ? TextDecoration.lineThrough : null;
    return Material(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: 8,
            vertical: compact ? 3 : 7,
          ),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color, width: 3)),
          ),
          child: compact
              ? Text(
                  event.allDay
                      ? event.title
                      : '${formatTime(event.start)} ${event.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, decoration: strike),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.timeLabel,
                      style: TextStyle(
                        fontSize: 12,
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        decoration: strike,
                      ),
                    ),
                    if (event.filter.isNotEmpty)
                      Text(
                        event.filter,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    if (event.status.isNotEmpty)
                      Text(
                        event.status,
                        style: const TextStyle(fontSize: 11, color: _muted),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _WeekView extends StatelessWidget {
  const _WeekView({
    required this.from,
    required this.today,
    required this.byDay,
    required this.onEvent,
    required this.onDay,
  });

  final DateTime from;
  final DateTime today;
  final Map<DateTime, List<AgendaEvent>> byDay;
  final ValueChanged<AgendaEvent> onEvent;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final days = [
      for (var i = 0; i < 7; i++) DateTime(from.year, from.month, from.day + i),
    ];
    Widget header(DateTime day) {
      final isToday = sameDay(day, today);
      return InkWell(
        onTap: () => onDay(day),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Text(
                agendaWeekdayShort[day.weekday - 1].toUpperCase(),
                style: const TextStyle(fontSize: 12, color: _muted),
              ),
              const SizedBox(height: 4),
              CircleAvatar(
                radius: 16,
                backgroundColor: isToday ? _accent : Colors.transparent,
                child: Text(
                  '${day.day}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: isToday ? Colors.white : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget events(DateTime day) {
      final list = byDay[day] ?? const <AgendaEvent>[];
      if (list.isEmpty) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Text(
            'Sin citas',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFB0B8C4), fontSize: 12),
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final event in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _EventTile(event: event, onTap: () => onEvent(event)),
            ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final day in days)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: sameDay(day, today) ? _todayFill : null,
                    border: Border.all(color: _border),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 56, child: header(day)),
                      const SizedBox(width: 8),
                      Expanded(child: events(day)),
                    ],
                  ),
                ),
            ],
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 360),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final day in days)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: sameDay(day, today) ? _todayFill : null,
                        border: Border.all(color: _border),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [header(day), const Divider(), events(day)],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MonthView extends StatelessWidget {
  const _MonthView({
    required this.anchor,
    required this.today,
    required this.byDay,
    required this.onDay,
  });

  final DateTime anchor;
  final DateTime today;
  final Map<DateTime, List<AgendaEvent>> byDay;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final from = agendaRange(AgendaView.month, anchor).from;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final height = compact ? 60.0 : 116.0;
        return Column(
          children: [
            Row(
              children: [
                for (final name in agendaWeekdayShort)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        name.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    ),
                  ),
              ],
            ),
            for (var week = 0; week < 6; week++)
              Row(
                children: [
                  for (var d = 0; d < 7; d++)
                    Expanded(
                      child: _monthCell(
                        DateTime(
                          from.year,
                          from.month,
                          from.day + week * 7 + d,
                        ),
                        height,
                        compact,
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _monthCell(DateTime day, double height, bool compact) {
    final events = byDay[day] ?? const <AgendaEvent>[];
    final inMonth = day.month == anchor.month;
    final isToday = sameDay(day, today);
    final shown = compact ? 0 : 3;
    return InkWell(
      key: Key('agenda-day-${isoDay(day)}'),
      onTap: () => onDay(day),
      child: Container(
        height: height,
        margin: const EdgeInsets.all(1.5),
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: isToday
              ? _todayFill
              : inMonth
              ? Colors.white
              : const Color(0xFFF7F8FA),
          border: Border.all(color: _border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${day.day}',
              style: TextStyle(
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                color: isToday
                    ? _accent
                    : inMonth
                    ? null
                    : const Color(0xFFB0B8C4),
              ),
            ),
            for (final event in events.take(shown))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: _EventTile(
                  event: event,
                  compact: true,
                  onTap: () => onDay(day),
                ),
              ),
            if (events.length > shown)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: compact
                    ? CircleAvatar(
                        radius: 9,
                        backgroundColor: _accent,
                        child: Text(
                          '${events.length}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : Text(
                        '+${events.length - shown} más',
                        style: const TextStyle(fontSize: 11, color: _accent),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _YearView extends StatelessWidget {
  const _YearView({
    required this.year,
    required this.today,
    required this.byDay,
    required this.onMonth,
    required this.onDay,
  });

  final int year;
  final DateTime today;
  final Map<DateTime, List<AgendaEvent>> byDay;
  final ValueChanged<int> onMonth;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 4
            : constraints.maxWidth >= 720
            ? 3
            : constraints.maxWidth >= 440
            ? 2
            : 1;
        final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var month = 1; month <= 12; month++)
              SizedBox(width: width, child: _miniMonth(month)),
          ],
        );
      },
    );
  }

  Widget _miniMonth(int month) {
    final first = DateTime(year, month);
    final from = startOfWeek(first);
    var count = 0;
    for (final entry in byDay.entries) {
      if (entry.key.year == year && entry.key.month == month) {
        count += entry.value.length;
      }
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: Key('agenda-month-$month'),
            onTap: () => onMonth(month),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    capitalize(agendaMonthNames[month - 1]),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (count > 0)
                  Text(
                    count == 1 ? '1 cita' : '$count citas',
                    style: const TextStyle(fontSize: 12, color: _accent),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final name in agendaWeekdayShort)
                Expanded(
                  child: Text(
                    name.substring(0, 1).toUpperCase(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 10, color: _muted),
                  ),
                ),
            ],
          ),
          for (var week = 0; week < 6; week++)
            Row(
              children: [
                for (var d = 0; d < 7; d++)
                  Expanded(
                    child: _miniDay(
                      DateTime(from.year, from.month, from.day + week * 7 + d),
                      month,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _miniDay(DateTime day, int month) {
    if (day.month != month) return const SizedBox(height: 24);
    final has = (byDay[day] ?? const []).isNotEmpty;
    final isToday = sameDay(day, today);
    return InkWell(
      onTap: () => onDay(day),
      customBorder: const CircleBorder(),
      child: Container(
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isToday
              ? _accent
              : has
              ? const Color(0xFFD6E6FB)
              : null,
        ),
        child: Text(
          '${day.day}',
          style: TextStyle(
            fontSize: 11,
            fontWeight: has || isToday ? FontWeight.w700 : null,
            color: isToday ? Colors.white : null,
          ),
        ),
      ),
    );
  }
}

class _EventDialog extends StatefulWidget {
  const _EventDialog({
    required this.event,
    required this.filterName,
    required this.canCancel,
    required this.onCancel,
  });

  final AgendaEvent event;
  final String filterName;
  final bool canCancel;
  final Future<AgendaWriteResult> Function() onCancel;

  @override
  State<_EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<_EventDialog> {
  bool _confirming = false;
  bool _working = false;
  AgendaWriteResult? _result;

  Future<void> _cancel() async {
    setState(() => _working = true);
    final result = await widget.onCancel();
    if (!mounted) return;
    if (result.ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _working = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final result = _result;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: const TextStyle(color: _muted)),
          ),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );
    final cancellable =
        widget.canCancel && event.cancellable && !event.cancelled;
    return AlertDialog(
      title: Text(event.title),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row('Fecha', formatLongDay(event.start)),
            row('Hora', event.timeLabel),
            if (event.filter.isNotEmpty) row(widget.filterName, event.filter),
            if (event.status.isNotEmpty) row('Estado', event.status),
            if (event.detail.isNotEmpty) row('Detalle', event.detail),
            if (_confirming && result == null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  '¿Seguro que quieres cancelar esta cita? Se enviará la '
                  'cancelación a la API.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            if (result != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  result.uncertain
                      ? 'No sabemos si la API canceló la cita (${result.message}). '
                            'Actualiza la agenda para verificarlo antes de intentarlo otra vez.'
                      : 'No se pudo cancelar: ${result.message}',
                  style: TextStyle(
                    color: result.uncertain
                        ? const Color(0xFF9A6200)
                        : const Color(0xFFC62828),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _working
              ? null
              : () => Navigator.pop(context, result?.uncertain == true),
          child: Text(_confirming && result == null ? 'Volver' : 'Cerrar'),
        ),
        if (cancellable && result?.uncertain != true)
          FilledButton(
            key: const Key('agenda-cancel-event'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC62828),
            ),
            onPressed: _working
                ? null
                : _confirming
                ? _cancel
                : () => setState(() {
                    _confirming = true;
                    _result = null;
                  }),
            child: Text(
              _working
                  ? 'Cancelando…'
                  : _confirming
                  ? 'Sí, cancelar cita'
                  : 'Cancelar cita',
            ),
          ),
      ],
    );
  }
}

class _NewAppointmentDialog extends StatefulWidget {
  const _NewAppointmentDialog({
    required this.tenantId,
    required this.repository,
    required this.config,
    required this.filters,
    required this.initialFilter,
    required this.day,
  });

  final String tenantId;
  final AgendaRepository repository;
  final AgendaApiConfig config;
  final List<AgendaFilterOption> filters;
  final String initialFilter;
  final DateTime day;

  @override
  State<_NewAppointmentDialog> createState() => _NewAppointmentDialogState();
}

class _NewAppointmentDialogState extends State<_NewAppointmentDialog> {
  static const _durations = [15, 20, 30, 45, 60, 90, 120];
  // One key per dialog: retrying the same appointment reuses it so the API
  // can deduplicate it.
  final _key = newIdempotencyKey();
  final _title = TextEditingController();
  final _notes = TextEditingController();
  late DateTime _day = dateOnly(widget.day);
  int _minutes = 9 * 60;
  int _duration = 30;
  late String _filter = widget.initialFilter;
  bool _saving = false;
  AgendaWriteResult? _result;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _needsFilter =>
      widget.filters.isNotEmpty &&
      (widget.config.createFields['filter'] ?? '').isNotEmpty;

  Future<void> _save() async {
    if (_needsFilter && _filter.isEmpty) {
      setState(
        () => _result = AgendaWriteResult(
          ok: false,
          message: 'Elige ${widget.config.filterName.toLowerCase()}.',
        ),
      );
      return;
    }
    setState(() {
      _saving = true;
      _result = null;
    });
    final start = DateTime(
      _day.year,
      _day.month,
      _day.day,
      _minutes ~/ 60,
      _minutes % 60,
    );
    final result = await widget.repository.createEvent(
      widget.tenantId,
      idempotencyKey: _key,
      start: start,
      end: start.add(Duration(minutes: _duration)),
      title: _title.text.trim(),
      filter: _needsFilter ? _filter : null,
      notes: _notes.text.trim(),
    );
    if (!mounted) return;
    if (result.ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _saving = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final uncertain = result?.uncertain == true;
    final fields = widget.config.createFields;
    return AlertDialog(
      title: const Text('Nueva cita'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Día anterior',
                    onPressed: () => setState(
                      () =>
                          _day = DateTime(_day.year, _day.month, _day.day - 1),
                    ),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      formatLongDay(_day),
                      key: const Key('agenda-new-day'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Día siguiente',
                    onPressed: () => setState(
                      () =>
                          _day = DateTime(_day.year, _day.month, _day.day + 1),
                    ),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: _minutes,
                      decoration: const InputDecoration(
                        labelText: 'Hora de inicio',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (var m = 6 * 60; m < 22 * 60; m += 15)
                          DropdownMenuItem(
                            value: m,
                            child: Text('${two(m ~/ 60)}:${two(m % 60)}'),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _minutes = value ?? _minutes),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: _duration,
                      decoration: const InputDecoration(
                        labelText: 'Duración',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final minutes in _durations)
                          DropdownMenuItem(
                            value: minutes,
                            child: Text(
                              minutes < 60
                                  ? '$minutes min'
                                  : minutes % 60 == 0
                                  ? '${minutes ~/ 60} h'
                                  : '${minutes ~/ 60} h ${minutes % 60} min',
                            ),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _duration = value ?? _duration),
                    ),
                  ),
                ],
              ),
              if ((fields['title'] ?? '').isNotEmpty) ...[
                const SizedBox(height: 12),
                TextField(
                  key: const Key('agenda-new-title'),
                  controller: _title,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Motivo o paciente',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              if (_needsFilter) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('agenda-new-filter'),
                  isExpanded: true,
                  initialValue:
                      widget.filters.any((option) => option.value == _filter)
                      ? _filter
                      : null,
                  decoration: InputDecoration(
                    labelText: widget.config.filterName,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    for (final option in widget.filters)
                      DropdownMenuItem(
                        value: option.value,
                        child: Text(option.label),
                      ),
                  ],
                  onChanged: (value) => setState(() => _filter = value ?? ''),
                ),
              ],
              if ((fields['notes'] ?? '').isNotEmpty) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _notes,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Notas',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              if (result != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    uncertain
                        ? 'No sabemos si la API registró la cita '
                              '(${result.message}). Cierra y revisa la agenda '
                              'antes de intentarlo otra vez.'
                        : result.message.isEmpty
                        ? 'No se pudo crear la cita.'
                        : result.message,
                    key: const Key('agenda-new-result'),
                    style: TextStyle(
                      color: uncertain
                          ? const Color(0xFF9A6200)
                          : const Color(0xFFC62828),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving
              ? null
              : () => Navigator.pop(context, uncertain ? false : null),
          child: Text(uncertain ? 'Cerrar' : 'Cancelar'),
        ),
        if (!uncertain)
          FilledButton(
            key: const Key('agenda-new-save'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Creando…' : 'Crear cita'),
          ),
      ],
    );
  }
}
