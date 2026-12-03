import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'validation_queue.dart';

class ValidationQueueButton extends StatefulWidget {
  const ValidationQueueButton({
    super.key,
    required this.tenantId,
    required this.onOpenConversation,
    this.repository,
  });

  final String tenantId;
  final ValueChanged<HumanValidation> onOpenConversation;
  final ValidationRepository? repository;

  @override
  State<ValidationQueueButton> createState() => _ValidationQueueButtonState();
}

class _ValidationQueueButtonState extends State<ValidationQueueButton> {
  late _ValidationQueue _queue;
  Timer? _timer;
  void Function()? _stopWatching;
  DialogRoute<HumanValidation>? _route;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    final repository =
        widget.repository ?? ValidationRepository(Supabase.instance.client);
    final queue = _queue = _ValidationQueue(repository, widget.tenantId);
    queue.load();
    _stopWatching = repository.watch(widget.tenantId, () => queue.load());
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => queue.load());
  }

  @override
  void didUpdateWidget(covariant ValidationQueueButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tenantId != widget.tenantId ||
        oldWidget.repository != widget.repository) {
      _stop();
      _start();
    }
  }

  void _stop() {
    _timer?.cancel();
    _stopWatching?.call();
    _queue.dispose();
    final route = _route;
    _route = null;
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
      });
    }
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  Future<void> _open() async {
    if (_route != null) return;
    final queue = _queue;
    queue.load();
    final route = _route = DialogRoute<HumanValidation>(
      context: context,
      builder: (context) => _ValidationDialog(queue: queue),
    );
    final selected = await Navigator.of(context).push(route);
    if (_route == route) _route = null;
    if (mounted && queue == _queue && selected != null) {
      widget.onOpenConversation(selected);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _queue,
    builder: (context, _) {
      final error = _queue.error != null;
      final total = _queue.page?.total ?? 0;
      final icon = Badge(
        isLabelVisible: error || total > 0,
        backgroundColor: error
            ? Theme.of(context).colorScheme.error
            : const Color(0xFFE78137),
        label: Text(error ? '!' : '$total'),
        child: const Icon(Icons.fact_check_outlined),
      );
      final tooltip = error
          ? 'No se pudieron actualizar las validaciones'
          : 'Validaciones pendientes: $total';
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Tooltip(
          message: tooltip,
          child: MediaQuery.sizeOf(context).width < 700
              ? IconButton(
                  onPressed: _open,
                  icon: icon,
                  tooltip: 'Validaciones',
                )
              : TextButton.icon(
                  onPressed: _open,
                  icon: icon,
                  label: const Text('Validaciones'),
                ),
        ),
      );
    },
  );
}

class _ValidationQueue extends ChangeNotifier {
  _ValidationQueue(this.repository, this.tenantId);
  final ValidationRepository repository;
  final String tenantId;
  ValidationPage? page;
  int offset = 0;
  bool loading = false;
  String? busyId;
  String? error;
  String? decisionError;
  int _request = 0;
  bool _disposed = false;

  Future<void> load({int? at}) async {
    if (_disposed) return;
    final request = ++_request;
    final nextOffset = at ?? offset;
    loading = true;
    notifyListeners();
    try {
      final result = await repository.load(tenantId, nextOffset);
      if (_disposed || request != _request) return;
      if (nextOffset > 0 && result.items.isEmpty) {
        await load(at: result.total == 0 ? 0 : ((result.total - 1) ~/ 20) * 20);
        return;
      }
      page = result;
      offset = nextOffset;
      error = null;
    } catch (failure) {
      if (_disposed || request != _request) return;
      page = null;
      error = failure is PostgrestException ? failure.message : '$failure';
    } finally {
      if (!_disposed && request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> decide(HumanValidation item, bool approve, String reason) async {
    if (_disposed || busyId != null) return;
    busyId = item.conversationId;
    decisionError = null;
    notifyListeners();
    try {
      await repository.resolve(
        tenantId,
        item,
        approve: approve,
        reason: reason,
      );
      await load();
    } catch (failure) {
      if (!_disposed) {
        decisionError = failure is PostgrestException
            ? failure.message
            : '$failure';
        await load();
      }
    } finally {
      if (!_disposed) {
        busyId = null;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _request++;
    super.dispose();
  }
}

class _ValidationDialog extends StatefulWidget {
  const _ValidationDialog({required this.queue});
  final _ValidationQueue queue;
  @override
  State<_ValidationDialog> createState() => _ValidationDialogState();
}

class _ValidationDialogState extends State<_ValidationDialog> {
  _ValidationQueue get queue => widget.queue;
  DialogRoute<String>? _decisionRoute;

  Future<void> _decide(
    BuildContext context,
    HumanValidation item,
    bool approve,
  ) async {
    final route = _decisionRoute = DialogRoute<String>(
      context: context,
      builder: (_) => _DecisionDialog(name: item.name, approve: approve),
    );
    final reason = await Navigator.of(context).push(route);
    if (_decisionRoute == route) _decisionRoute = null;
    if (reason != null && mounted) {
      await queue.decide(item, approve, reason);
    }
  }

  @override
  void dispose() {
    final route = _decisionRoute;
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    alignment: Alignment.topRight,
    insetPadding: const EdgeInsets.all(16),
    constraints: const BoxConstraints(maxWidth: 580),
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      height: (MediaQuery.sizeOf(context).height - 32).clamp(0.0, 780.0),
      child: AnimatedBuilder(
        animation: queue,
        builder: (context, _) {
          final theme = Theme.of(context);
          final page = queue.page;
          final busy = queue.busyId != null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 8, 12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.fact_check_outlined,
                      color: Color(0xFF2873C8),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Validaciones pendientes',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (page != null)
                      Chip(
                        label: Text('${page.total}'),
                        backgroundColor: const Color(0xFFFFE9D7),
                        side: BorderSide.none,
                      ),
                    IconButton(
                      tooltip: 'Actualizar validaciones',
                      onPressed: queue.loading || busy
                          ? null
                          : () => queue.load(),
                      icon: const Icon(Icons.refresh),
                    ),
                    IconButton(
                      tooltip: 'Cerrar validaciones',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: Text(
                  'Solicitudes del bot, de la más antigua a la más reciente. Solo ves los números autorizados.',
                  style: TextStyle(color: Colors.black54, fontSize: 12),
                ),
              ),
              if (queue.loading)
                const LinearProgressIndicator(minHeight: 2)
              else
                const Divider(height: 1),
              if (queue.decisionError != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    queue.decisionError!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              Expanded(
                child: queue.error != null
                    ? Center(
                        child: SingleChildScrollView(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.error_outline, size: 36),
                                const SizedBox(height: 12),
                                Text(
                                  'No se pudieron cargar las validaciones.\n${queue.error}',
                                  textAlign: TextAlign.center,
                                ),
                                TextButton(
                                  onPressed: () => queue.load(),
                                  child: const Text('Reintentar'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : page == null
                    ? const Center(child: CircularProgressIndicator())
                    : page.items.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.task_alt,
                              size: 48,
                              color: Color(0xFF22A35A),
                            ),
                            SizedBox(height: 12),
                            Text('No hay validaciones pendientes'),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: page.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final item = page.items[index];
                          return _ValidationCard(
                            item: item,
                            busy: queue.busyId == item.conversationId,
                            onApprove: busy
                                ? null
                                : () => _decide(context, item, true),
                            onDeny: busy
                                ? null
                                : () => _decide(context, item, false),
                            onOpen: busy
                                ? null
                                : () => Navigator.pop(context, item),
                          );
                        },
                      ),
              ),
              const Divider(height: 1),
              if (page != null && page.total > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${queue.offset + 1}–${queue.offset + page.items.length} de ${page.total}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Validaciones anteriores',
                        onPressed: queue.offset == 0 || queue.loading || busy
                            ? null
                            : () => queue.load(at: queue.offset - 20),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        tooltip: 'Más validaciones',
                        onPressed:
                            queue.offset + page.items.length >= page.total ||
                                queue.loading ||
                                busy
                            ? null
                            : () => queue.load(at: queue.offset + 20),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _ValidationCard extends StatelessWidget {
  const _ValidationCard({
    required this.item,
    required this.busy,
    this.onApprove,
    this.onDeny,
    this.onOpen,
  });
  final HumanValidation item;
  final bool busy;
  final VoidCallback? onApprove;
  final VoidCallback? onDeny;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fields = item.patient;
    final coverage = [
      fields.value('eps'),
      fields.value('coverage'),
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    final elapsed = DateTime.now().toUtc().difference(
      DateTime.parse(item.requestedAt),
    );
    final minutes = elapsed.inMinutes.clamp(0, 9999999);
    final waiting = minutes < 60
        ? '${minutes}m'
        : '${minutes ~/ 60}h ${minutes % 60}m';
    final words = item.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2);
    final initials = words
        .map((word) => String.fromCharCode(word.runes.first))
        .join()
        .toUpperCase();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5EAF1)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xFFEAF2FF),
                foregroundColor: const Color(0xFF2873C8),
                child: Text(initials.isEmpty ? '?' : initials),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (item.phone.isNotEmpty)
                      Text(item.phone, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 6),
                    Text(
                      coverage.isEmpty
                          ? 'Sin EPS o tipo de atención registrado'
                          : coverage,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF5C6B7E),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _DetailPill(
                icon: Icons.hourglass_bottom,
                text: 'Esperando: $waiting',
              ),
              const _DetailPill(
                icon: Icons.pending_outlined,
                text: 'Pendiente',
              ),
            ],
          ),
          if (fields.value('document') case final String document)
            _DetailLine(label: 'Documento', value: document),
          if (item.flowName case final String flow)
            _DetailLine(label: 'Flujo', value: flow),
          _DetailLine(
            label: 'Número',
            value: [item.accountName, item.accountPhone]
                .whereType<String>()
                .where((s) => s.isNotEmpty)
                .toSet()
                .join(' · '),
          ),
          if (fields.value('last_appointment') case final String appointment)
            _DetailLine(label: 'Última cita', value: appointment),
          if (item.preview?.isNotEmpty == true)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F7FB),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                item.preview!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (busy)
                const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              IconButton.filled(
                tooltip: 'Aprobar validación de ${item.name}',
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF22B85B),
                ),
                onPressed: onApprove,
                icon: const Icon(Icons.check),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Rechazar validación de ${item.name}',
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFEC434E),
                ),
                onPressed: onDeny,
                icon: const Icon(Icons.close),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'Abrir conversación de ${item.name}',
                onPressed: onOpen,
                icon: const Icon(
                  Icons.chat_bubble_outline,
                  color: Color(0xFF2873C8),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailPill extends StatelessWidget {
  const _DetailPill({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF1E5),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: const Color(0xFFA35B17)),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(fontSize: 11, color: Color(0xFFA35B17)),
        ),
      ],
    ),
  );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          TextSpan(text: value),
        ],
      ),
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.name, required this.approve});
  final String name;
  final bool approve;
  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _reason = TextEditingController();
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.approve ? 'Aprobar validación' : 'Rechazar validación'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Text(
            widget.approve
                ? 'El bot continuará por la salida Aprobada del flujo. Esta acción no confirma una cita por sí sola.'
                : 'El bot continuará por la salida Denegada y recibirá el motivo indicado.',
          ),
          if (!widget.approve) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _reason,
              autofocus: true,
              maxLength: 1000,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Motivo obligatorio',
              ),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: widget.approve || _reason.text.trim().isNotEmpty
            ? () => Navigator.pop(context, _reason.text.trim())
            : null,
        child: Text(
          widget.approve ? 'Confirmar aprobación' : 'Confirmar rechazo',
        ),
      ),
    ],
  );
}
