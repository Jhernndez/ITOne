enum AgendaView { week, month, year }

enum AgendaSourceKind { none, api, outlook, google }

AgendaSourceKind agendaSourceKind(Object? value) =>
    AgendaSourceKind.values.firstWhere(
      (kind) => kind.name == value,
      orElse: () => AgendaSourceKind.none,
    );

const agendaMonthNames = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];
const agendaWeekdayShort = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const agendaWeekdayNames = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

String capitalize(String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime startOfWeek(DateTime value) {
  final day = dateOnly(value);
  return DateTime(day.year, day.month, day.day - (day.weekday - 1));
}

String isoDay(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

String two(int value) => value.toString().padLeft(2, '0');

String formatTime(DateTime value) => '${two(value.hour)}:${two(value.minute)}';

String formatLongDay(DateTime value) =>
    '${capitalize(agendaWeekdayNames[value.weekday - 1])} ${value.day} de '
    '${agendaMonthNames[value.month - 1]} de ${value.year}';

String utcOffset(Duration offset) {
  final sign = offset.isNegative ? '-' : '+';
  final minutes = offset.inMinutes.abs();
  return '$sign${two(minutes ~/ 60)}:${two(minutes % 60)}';
}

/// ISO-8601 with the device offset, e.g. `2026-12-14T09:00:00-05:00`.
String isoWithOffset(DateTime local) =>
    '${isoDay(local)}T${two(local.hour)}:${two(local.minute)}:00'
    '${utcOffset(local.timeZoneOffset)}';

/// Inclusive day range loaded for a view. Month views cover the full 6x7 grid.
({DateTime from, DateTime to}) agendaRange(AgendaView view, DateTime anchor) {
  switch (view) {
    case AgendaView.week:
      final from = startOfWeek(anchor);
      return (from: from, to: DateTime(from.year, from.month, from.day + 6));
    case AgendaView.month:
      final from = startOfWeek(DateTime(anchor.year, anchor.month));
      return (from: from, to: DateTime(from.year, from.month, from.day + 41));
    case AgendaView.year:
      return (from: DateTime(anchor.year), to: DateTime(anchor.year, 12, 31));
  }
}

DateTime shiftAnchor(AgendaView view, DateTime anchor, int delta) =>
    switch (view) {
      AgendaView.week => DateTime(
        anchor.year,
        anchor.month,
        anchor.day + 7 * delta,
      ),
      AgendaView.month => DateTime(anchor.year, anchor.month + delta),
      AgendaView.year => DateTime(anchor.year + delta),
    };

String agendaTitle(AgendaView view, DateTime anchor) {
  switch (view) {
    case AgendaView.week:
      final range = agendaRange(view, anchor);
      final from = range.from;
      final to = range.to;
      if (from.month == to.month) {
        return '${from.day} – ${to.day} de ${agendaMonthNames[to.month - 1]} '
            '${to.year}';
      }
      return '${from.day} ${agendaMonthNames[from.month - 1].substring(0, 3)}'
          '${from.year == to.year ? '' : ' ${from.year}'} – ${to.day} '
          '${agendaMonthNames[to.month - 1].substring(0, 3)} ${to.year}';
    case AgendaView.month:
      return '${capitalize(agendaMonthNames[anchor.month - 1])} ${anchor.year}';
    case AgendaView.year:
      return '${anchor.year}';
  }
}

class AgendaEvent {
  AgendaEvent({
    required this.id,
    required this.start,
    required this.end,
    required this.allDay,
    required this.title,
    required this.filter,
    required this.status,
    required this.detail,
  });

  factory AgendaEvent.fromJson(Map<String, dynamic> json) {
    final rawStart = '${json['start'] ?? ''}';
    return AgendaEvent(
      id: '${json['id'] ?? ''}',
      start: _parse(rawStart),
      end: json['end'] == null ? null : _parse('${json['end']}'),
      allDay: !rawStart.contains('T'),
      title: '${json['title'] ?? 'Cita'}',
      filter: '${json['filter'] ?? ''}',
      status: '${json['status'] ?? ''}',
      detail: '${json['detail'] ?? ''}',
    );
  }

  static DateTime _parse(String value) {
    final parsed = DateTime.parse(value);
    return parsed.isUtc ? parsed.toLocal() : parsed;
  }

  final String id;
  final DateTime start;
  final DateTime? end;
  final bool allDay;
  final String title;
  final String filter;
  final String status;
  final String detail;

  bool get cancellable => id.isNotEmpty && !id.startsWith('row-');

  String get timeLabel => allDay
      ? 'Todo el día'
      : end == null
      ? formatTime(start)
      : '${formatTime(start)} – ${formatTime(end!)}';

  bool get cancelled {
    final value = status.toLowerCase();
    return value.contains('cancel') || value.contains('anulad');
  }
}

Map<DateTime, List<AgendaEvent>> eventsByDay(Iterable<AgendaEvent> events) {
  final result = <DateTime, List<AgendaEvent>>{};
  for (final event in events) {
    result.putIfAbsent(dateOnly(event.start), () => []).add(event);
  }
  for (final list in result.values) {
    list.sort((a, b) {
      if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
      return a.start.compareTo(b.start);
    });
  }
  return result;
}

final _safeKey = RegExp(r'^[A-Za-z0-9_\-]+$');

/// Field paths found in the first object of a sample listing.
List<String> samplePaths(Object? item, {String prefix = '', int depth = 0}) {
  if (item is! Map || depth > 3) return const [];
  final paths = <String>[];
  for (final entry in item.entries) {
    final key = '${entry.key}';
    if (!_safeKey.hasMatch(key)) continue;
    final path = prefix.isEmpty ? key : '$prefix.$key';
    final value = entry.value;
    if (value is Map) {
      paths.addAll(samplePaths(value, prefix: path, depth: depth + 1));
    } else if (value is! List) {
      paths.add(path);
    }
  }
  return paths;
}

/// Finds where the list lives in a sample response: `''` for a root list or
/// the first list-valued key of an object.
({String path, List<Object?> items})? sampleList(Object? body) {
  if (body is List) return (path: '', items: List<Object?>.from(body));
  if (body is Map) {
    for (final entry in body.entries) {
      if (entry.value is List && _safeKey.hasMatch('${entry.key}')) {
        return (
          path: '${entry.key}',
          items: List<Object?>.from(entry.value as List),
        );
      }
    }
  }
  return null;
}

String? guessPath(List<String> paths, List<String> hints) {
  for (final hint in hints) {
    for (final path in paths) {
      if (path.split('.').last.toLowerCase() == hint) return path;
    }
  }
  for (final hint in hints) {
    for (final path in paths) {
      if (path.toLowerCase().contains(hint)) return path;
    }
  }
  return null;
}
