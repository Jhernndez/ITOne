import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'services/browser_notifications.dart';
import 'services/password_recovery_marker.dart';
import 'services/whatsapp_signup.dart';
import 'features/tenant_users/tenant_users_panel.dart';
import 'features/agenda/agenda_page.dart';
import 'features/automations/flow_builder.dart';
import 'features/automations/bot_controls.dart';
import 'features/automations/validation_queue.dart';
import 'features/automations/validation_queue_panel.dart';
import 'features/external_api/external_api_panel.dart';
import 'features/whatsapp/whatsapp_connection_header.dart';
import 'features/whatsapp/cloud_number_form.dart';
import 'features/whatsapp/patient_profile_panel.dart';
import 'features/whatsapp/platform_whatsapp_settings.dart';
import 'features/whatsapp/message_image.dart';
import 'features/whatsapp/message_status.dart';
import 'features/whatsapp_templates/whatsapp_templates_panel.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (_isPrivacyPolicyRoute()) {
    runApp(const IToneApp(publicPage: PrivacyPolicyPage()));
    return;
  }

  if (_supabaseUrl.isEmpty || _supabasePublishableKey.isEmpty) {
    runApp(const IToneApp(configurationError: true));
    return;
  }

  final initialUri = Uri.base;
  await Supabase.initialize(
    url: _supabaseUrl,
    publishableKey: _supabasePublishableKey,
  );
  runApp(IToneApp(
    initialRecovery: isRecoveryCallbackForSession(
      initialUri,
      Supabase.instance.client.auth.currentSession,
    ),
  ));
}

bool isRecoveryCallbackForSession(Uri uri, Session? session) {
  final fragment = Uri.splitQueryString(uri.fragment);
  final type = fragment['type'] ?? uri.queryParameters['type'];
  final token = fragment['access_token'] ?? uri.queryParameters['access_token'];
  return type == 'recovery' &&
      token != null &&
      token == session?.accessToken;
}

class IToneApp extends StatelessWidget {
  const IToneApp({
    super.key,
    this.configurationError = false,
    this.publicPage,
    this.initialRecovery = false,
  });

  final bool configurationError;
  final Widget? publicPage;
  final bool initialRecovery;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ITONE',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5F6870),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: publicPage ??
          (configurationError
          ? const ConfigurationErrorPage()
          : AuthGate(initialRecovery: initialRecovery)),
    );
  }
}

bool _isPrivacyPolicyRoute() {
  final path = Uri.base.path.replaceFirst(RegExp(r'/$'), '');
  return path == '/privacy' || path == '/privacy-policy';
}

class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 24,
        title: Row(
          children: [
            Image.network(
              '/branding/itone-logo-transparent.png',
              width: 150,
              height: 38,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.business, color: Color(0xFF1264D8)),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Card(
              elevation: 0,
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: DefaultTextStyle(
                  style: const TextStyle(
                    color: Color(0xFF263238),
                    fontSize: 16,
                    height: 1.55,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Política de privacidad',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Última actualización: 24 de septiembre de 2026',
                        style: TextStyle(color: Color(0xFF607D8B)),
                      ),
                      const SizedBox(height: 28),
                      const _PrivacySection(
                        title: '1. Responsable del tratamiento',
                        children: [
                          Text(
                            'IT DATA SAS, responsable de la plataforma ITONE, '
                            'administra y protege los datos tratados a través '
                            'de este servicio. Para consultas sobre privacidad '
                            'o solicitudes de los titulares, utiliza los canales '
                            'de contacto oficiales de IT DATA SAS.',
                          ),
                        ],
                      ),
                      const _PrivacySection(
                        title: '2. Alcance de ITONE',
                        children: [
                          Text(
                            'ITONE es una plataforma SaaS empresarial para '
                            'gestionar operaciones, clientes, comunicaciones, '
                            'tickets, automatizaciones e integraciones externas. '
                            'Cada empresa usuaria administra su propio espacio '
                            'empresarial y es responsable de definir los datos '
                            'que incorpora y las instrucciones de tratamiento.',
                          ),
                        ],
                      ),
                      const _PrivacySection(
                        title: '3. Información que podemos tratar',
                        children: [
                          Text(
                            'Según los módulos y servicios activados, podemos '
                            'tratar datos de cuenta y contacto, información de '
                            'la empresa, perfiles y permisos de usuarios, '
                            'registros de auditoría, conversaciones y mensajes '
                            'de WhatsApp, archivos cargados, configuraciones e '
                            'información técnica necesaria para seguridad y '
                            'operación del servicio.',
                          ),
                        ],
                      ),
                      const _PrivacySection(
                        title: '4. Finalidades',
                        children: [
                          Text(
                            'Los datos se utilizan para prestar y mantener '
                            'ITONE, autenticar usuarios, aplicar permisos y '
                            'aislamiento por empresa, procesar integraciones '
                            'solicitadas, enviar comunicaciones operativas, '
                            'prevenir abusos y mantener la seguridad, cumplir '
                            'obligaciones legales y mejorar la confiabilidad '
                            'del servicio.',
                          ),
                        ],
                      ),
                      const _PrivacySection(
                        title: '5. WhatsApp y proveedores externos',
                        children: [
                          Text(
                            'Cuando una empresa conecta WhatsApp, ITONE procesa '
                            'la información necesaria para recibir y enviar '
                            'mensajes mediante los servicios de Meta, conforme '
                            'a la autorización otorgada por esa empresa y a '
                            'las políticas aplicables de Meta. También podemos '
                            'utilizar proveedores de infraestructura y '
                            'almacenamiento, como Supabase, bajo controles de '
                            'seguridad y confidencialidad.',
                          ),
                        ],
                      ),
                      const _PrivacySection(
                        title: '6. Seguridad y conservación',
                        children: [
                          Text(
                            'Aplicamos controles de autenticación, permisos '
                            'por empresa, políticas de acceso y registros de '
                            'auditoría. Conservamos la información durante el '
                            'tiempo necesario para prestar el servicio, cumplir '
                            'obligaciones legales o atender reclamaciones, y '
                            'la eliminamos o anonimizamos cuando corresponda.',
                          ),
                        ],
                      ),
                      const _PrivacySection(
                        title: '7. Derechos de los titulares',
                        children: [
                          Text(
                            'Los titulares pueden solicitar conocer, actualizar, '
                            'rectificar o eliminar sus datos, así como consultar '
                            'el uso de la información, de acuerdo con la '
                            'legislación aplicable. Las solicitudes deben '
                            'presentarse a IT DATA SAS o a la empresa cliente '
                            'que administra el espacio donde fueron tratados.',
                          ),
                        ],
                      ),
                      const _PrivacySection(
                        title: '8. Contacto y cambios',
                        children: [
                          Text(
                            'Para preguntas sobre esta política o solicitudes '
                            'relacionadas con privacidad, contacta a IT DATA SAS '
                            'por sus canales corporativos oficiales. Esta política '
                            'puede actualizarse para reflejar cambios legales, '
                            'operativos o tecnológicos; la fecha de actualización '
                            'se mostrará en esta página.',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PrivacySection extends StatelessWidget {
  const _PrivacySection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    this.auth,
    this.initialRecovery = false,
    this.recoveryMarker,
  });

  final GoTrueClient? auth;
  final bool initialRecovery;
  final PasswordRecoveryMarker? recoveryMarker;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final _auth = widget.auth ?? Supabase.instance.client.auth;
  late final _marker = widget.recoveryMarker ?? PasswordRecoveryMarker();
  late final Stream<AuthState> _events = _auth.onAuthStateChange.map((state) {
    if (state.event == AuthChangeEvent.passwordRecovery) {
      _recovering = true;
      _marker.userId = state.session?.user.id;
    } else if (state.event == AuthChangeEvent.signedOut) {
      _recovering = false;
      _marker.clear();
    } else if (state.event == AuthChangeEvent.signedIn &&
        state.session?.user.id != _marker.userId) {
      _recovering = false;
      _marker.clear();
    } else if (state.session != null &&
        state.session!.user.id == _marker.userId) {
      _recovering = true;
    }
    return state;
  });
  bool _recovering = false;

  @override
  void initState() {
    super.initState();
    final userId = _auth.currentUser?.id;
    _recovering = userId != null &&
        (widget.initialRecovery || userId == _marker.userId);
    if (_recovering) _marker.userId = userId;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: _events,
      builder: (context, snapshot) {
        if (_auth.currentSession == null) {
          return const AuthPage();
        }
        if (_recovering) {
          return PasswordSetupPage(
            auth: _auth,
            isRecovery: true,
            onRecoveryComplete: () => setState(() {
              _marker.clear();
              _recovering = false;
            }),
          );
        }
        return const TenantRouter();
      },
    );
  }
}

class TenantRouter extends StatelessWidget {
  const TenantRouter({super.key});

  Future<WorkspaceOptions> _workspaces() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser!;
    final disabled =
        await client.rpc('is_current_user_disabled') as bool? ?? false;
    if (disabled) {
      await client.auth.signOut();
      throw const AuthException(
        'Tu usuario está deshabilitado. Contacta al administrador.',
      );
    }
    final invitationId = user.userMetadata?['platform_invitation_id'];
    final invitationAccepted =
        user.userMetadata?['platform_invitation_accepted'] == true;

    if (invitationId is String &&
        invitationId.isNotEmpty &&
        !invitationAccepted) {
      await client.rpc(
        'accept_platform_invitation',
        params: {'p_invitation_id': invitationId},
      );
      await client.auth.updateUser(
        UserAttributes(
          data: {...?user.userMetadata, 'platform_invitation_accepted': true},
        ),
      );
    }

    final memberships = await client
        .from('tenant_memberships')
        .select('tenant_id, role, is_active, tenants(name, slug)')
        .eq('user_id', user.id);
    final platformMemberships = await client
        .from('platform_memberships')
        .select('role')
        .eq('user_id', user.id);
    return WorkspaceOptions(
      tenantMemberships: List<Map<String, dynamic>>.from(
        memberships.where((membership) => membership['is_active'] == true),
      ),
      hasInactiveMemberships: memberships.any(
        (membership) => membership['is_active'] == false,
      ),
      platformMembership: platformMemberships.isEmpty
          ? null
          : Map<String, dynamic>.from(platformMemberships.first),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    if (user?.appMetadata['must_set_password'] == true ||
        user?.userMetadata?['must_set_password'] == true) {
      return const PasswordSetupPage();
    }
    return FutureBuilder<WorkspaceOptions>(
      future: _workspaces(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return ErrorPage(
            message:
                'No fue posible cargar el espacio empresarial.\n${snapshot.error}',
            onRetry: () => (context as Element).markNeedsBuild(),
          );
        }
        final workspaces = snapshot.data!;
        if (workspaces.isEmpty) {
          if (workspaces.hasInactiveMemberships) {
            return Scaffold(
              appBar: AppBar(title: const Text('Sin acceso activo')),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Tu acceso a las empresas está desactivado. '
                        'Contacta a su administrador.',
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () => (context as Element).markNeedsBuild(),
                        child: const Text('Reintentar'),
                      ),
                      TextButton(
                        onPressed: () =>
                            Supabase.instance.client.auth.signOut(),
                        child: const Text('Cerrar sesión'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          return const TenantOnboardingPage();
        }
        if (workspaces.hasMultiple) {
          return WorkspaceSelector(workspaces: workspaces);
        }
        if (workspaces.platformMembership != null) {
          return PlatformWorkspacePage(
            role: workspaces.platformMembership!['role'] as String,
          );
        }
        return TenantWorkspacePage(
          membership: workspaces.tenantMemberships.first,
        );
      },
    );
  }
}

class WorkspaceOptions {
  const WorkspaceOptions({
    required this.tenantMemberships,
    required this.platformMembership,
    this.hasInactiveMemberships = false,
  });

  final List<Map<String, dynamic>> tenantMemberships;
  final Map<String, dynamic>? platformMembership;
  final bool hasInactiveMemberships;

  bool get isEmpty => tenantMemberships.isEmpty && platformMembership == null;
  bool get hasMultiple =>
      platformMembership != null || tenantMemberships.length > 1;
}

class WorkspaceSelector extends StatelessWidget {
  const WorkspaceSelector({super.key, required this.workspaces});

  final WorkspaceOptions workspaces;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Selecciona un espacio'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: () => Supabase.instance.client.auth.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(32),
            shrinkWrap: true,
            children: [
              Text(
                'Tus espacios de trabajo',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Elige si deseas administrar la plataforma o una empresa.',
              ),
              const SizedBox(height: 24),
              if (workspaces.platformMembership != null)
                _WorkspaceCard(
                  title: 'ITONE Platform',
                  subtitle:
                      'Administración global · Rol: ${workspaces.platformMembership!['role']}',
                  icon: Icons.admin_panel_settings,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PlatformWorkspacePage(
                        role: workspaces.platformMembership!['role'] as String,
                      ),
                    ),
                  ),
                ),
              ...workspaces.tenantMemberships.map(
                (membership) => _WorkspaceCard(
                  title:
                      (membership['tenants'] as Map<String, dynamic>)['name']
                          as String,
                  subtitle:
                      'Identificador: ${(membership['tenants'] as Map<String, dynamic>)['slug']} · Rol: ${membership['role']}',
                  icon: Icons.business,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          TenantWorkspacePage(membership: membership),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkspaceCard extends StatelessWidget {
  const _WorkspaceCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

class PlatformWorkspacePage extends StatefulWidget {
  const PlatformWorkspacePage({super.key, required this.role});

  final String role;

  @override
  State<PlatformWorkspacePage> createState() => _PlatformWorkspacePageState();
}

class _PlatformWorkspacePageState extends State<PlatformWorkspacePage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ITONE Platform'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: () => Supabase.instance.client.auth.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(
                  'Administración de plataforma',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text('Rol: ${widget.role}'),
                const SizedBox(height: 24),
                if (widget.role == 'platform_owner')
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.chat_outlined),
                      title: const Text('WhatsApp y Meta'),
                      subtitle: const Text('Configuración global y diagnóstico por empresa'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const PlatformWhatsAppSettings(),
                        ),
                      ),
                    ),
                  ),
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.domain),
                    title: Text('Tenants y empresas'),
                    subtitle: Text(
                      'Aquí administraremos empresas, módulos, licencias e integraciones.',
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: Icon(Icons.security),
                    title: Text('Accesos de plataforma'),
                    subtitle: Text(
                      'Aquí concederemos permisos específicos a administradores e ingenieros.',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PlatformInvitationsPage(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const PlatformInvitationsPage(),
                    ),
                  ),
                  icon: const Icon(Icons.person_add),
                  label: const Text('Invitar administrador o ingeniero'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PlatformInvitationsPage extends StatefulWidget {
  const PlatformInvitationsPage({super.key});

  @override
  State<PlatformInvitationsPage> createState() =>
      _PlatformInvitationsPageState();
}

class _PlatformInvitationsPageState extends State<PlatformInvitationsPage> {
  final _emailController = TextEditingController();
  String? _platformRole;
  String? _tenantId;
  String _tenantRole = 'supervisor';
  List<Map<String, dynamic>> _tenants = [];
  List<Map<String, dynamic>> _accessUsers = [];
  final Set<String> _selectedUserIds = {};
  Map<String, dynamic>? _selectedUser;
  bool _loading = true;
  String? _error;
  String? _message;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final client = Supabase.instance.client;
      final tenants = await client
          .from('tenants')
          .select('id, name, slug')
          .order('name');
      final accessUsers =
          await client.rpc('list_platform_access') as List<dynamic>;
      if (!mounted) return;
      setState(() {
        _tenants = List<Map<String, dynamic>>.from(tenants);
        final grouped = <String, Map<String, dynamic>>{};
        for (final item in accessUsers) {
          final row = Map<String, dynamic>.from(item as Map);
          final userId = row['user_id'] as String;
          final user = grouped.putIfAbsent(
            userId,
            () => {...row, 'tenant_access': <Map<String, dynamic>>[]},
          );
          final tenantId = row['tenant_id'] as String?;
          if (tenantId != null) {
            (user['tenant_access'] as List<Map<String, dynamic>>).add({
              'tenant_id': tenantId,
              'tenant_name': row['tenant_name'],
              'tenant_role': row['tenant_role'],
            });
          }
        }
        _accessUsers = grouped.values.toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'No fue posible cargar las invitaciones.\n$error';
        _loading = false;
      });
    }
  }

  Future<void> _sendInvitation() async {
    final email = _emailController.text.trim().toLowerCase();
    if (!email.contains('@')) {
      setState(() => _error = 'Escribe un correo válido.');
      return;
    }
    setState(() {
      _error = null;
      _message = null;
    });
    try {
      await Supabase.instance.client.functions.invoke(
        'send-platform-invitation',
        body: {
          'email': email,
          'platform_role': _platformRole,
          'tenant_id': _tenantId,
          'tenant_role': _tenantId == null ? null : _tenantRole,
        },
      );
      _emailController.clear();
      if (mounted) {
        setState(() => _message = 'Invitación enviada correctamente.');
        await _loadData();
      }
    } on FunctionException catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'No fue posible enviar la invitación.\n$error');
      }
    }
  }

  Future<void> _updateAccess({
    required String userId,
    required String? platformRole,
    required List<Map<String, String>> tenantAccess,
  }) async {
    try {
      await Supabase.instance.client.rpc(
        'update_platform_access_bulk',
        params: {
          'p_user_id': userId,
          'p_platform_role': platformRole,
          'p_tenant_access': tenantAccess,
        },
      );
      if (mounted) {
        setState(() => _message = 'Permisos actualizados.');
        await _loadData();
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<bool> _manageUserAction(String userId, String action) async {
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'manage-platform-user',
        body: {'user_id': userId, 'action': action},
      );
      if (response.data is Map && (response.data as Map)['ok'] != true) {
        throw Exception(
          (response.data as Map)['error'] ?? 'La operación falló.',
        );
      }
      if (mounted) {
        setState(
          () => _message = action == 'reset_password'
              ? 'Enlace de restablecimiento enviado.'
              : 'Acción ejecutada correctamente.',
        );
        await _loadData();
      }
      return true;
    } on FunctionException catch (error) {
      if (mounted) setState(() => _error = error.toString());
      return false;
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'No fue posible ejecutar la acción.\n$error');
      }
      return false;
    }
  }

  Future<void> _removeTenantAccess(Map<String, dynamic> user) async {
    final tenantId = user['tenant_id'] as String?;
    if (tenantId == null) return;
    await Supabase.instance.client.rpc(
      'remove_user_from_tenant',
      params: {'p_user_id': user['user_id'], 'p_tenant_id': tenantId},
    );
    if (mounted) {
      setState(() => _message = 'Usuario eliminado del tenant.');
      await _loadData();
    }
  }

  Future<bool> _confirmUserAction(
    Map<String, dynamic> user,
    String action,
    String title,
    String message,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    if (action == 'remove_tenant') {
      await _removeTenantAccess(user);
      return true;
    }
    return await _manageUserAction(user['user_id'] as String, action);
  }

  void _selectUser(Map<String, dynamic> user, bool? selected) {
    final id = user['user_id'] as String;
    setState(() {
      if (selected == true) {
        _selectedUserIds.add(id);
        _selectedUser = user;
      } else {
        _selectedUserIds.remove(id);
        if (_selectedUser?['user_id'] == id) _selectedUser = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Invitaciones y accesos')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Usuarios activos',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: () => _openUserPanel(),
                  icon: const Icon(Icons.person_add),
                  label: const Text('Añadir usuario'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Selecciona un usuario para administrar su cuenta y permisos.',
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Colors.red)),
            ],
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(_message!, style: TextStyle(color: Colors.green)),
            ],
            const SizedBox(height: 20),
            Expanded(
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: _accessUsers.isEmpty
                    ? const Center(
                        child: Text('No hay usuarios con accesos asignados.'),
                      )
                    : SingleChildScrollView(
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('')),
                            DataColumn(label: Text('Usuario')),
                            DataColumn(label: Text('Correo')),
                            DataColumn(label: Text('Acceso')),
                            DataColumn(label: Text('Tenant')),
                            DataColumn(label: Text('Rol')),
                          ],
                          rows: _accessUsers.map((user) {
                            final id = user['user_id'] as String;
                            return DataRow(
                              onSelectChanged: (_) => _openUserPanel(user),
                              cells: [
                                DataCell(
                                  Checkbox(
                                    value: _selectedUserIds.contains(id),
                                    onChanged: (value) =>
                                        _selectUser(user, value),
                                  ),
                                ),
                                DataCell(Text(id.substring(0, 8))),
                                DataCell(Text(user['email'] as String? ?? '')),
                                DataCell(
                                  Text(
                                    user['platform_role'] as String? ??
                                        'Tenant',
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    ((user['tenant_access'] as List<dynamic>?)
                                                    ?.map(
                                                      (item) =>
                                                          (item
                                                              as Map)['tenant_name'],
                                                    )
                                                    .whereType<String>()
                                                    .join(', '))
                                                ?.isNotEmpty ==
                                            true
                                        ? (user['tenant_access']
                                                  as List<dynamic>)
                                              .map(
                                                (item) =>
                                                    (item
                                                        as Map)['tenant_name'],
                                              )
                                              .whereType<String>()
                                              .join(', ')
                                        : 'Sin tenant',
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    ((user['tenant_access'] as List<dynamic>?)
                                                    ?.map(
                                                      (item) =>
                                                          (item
                                                              as Map)['tenant_role'],
                                                    )
                                                    .whereType<String>()
                                                    .join(', '))
                                                ?.isNotEmpty ==
                                            true
                                        ? (user['tenant_access']
                                                  as List<dynamic>)
                                              .map(
                                                (item) =>
                                                    (item
                                                        as Map)['tenant_role'],
                                              )
                                              .whereType<String>()
                                              .join(', ')
                                        : 'Sin rol',
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openUserPanel([Map<String, dynamic>? user]) async {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Cerrar panel',
      barrierColor: Colors.black54,
      pageBuilder: (context, animation, secondaryAnimation) => Align(
        alignment: Alignment.centerRight,
        child: _UserSidePanel(
          user: user,
          tenants: _tenants,
          onSavePermissions: _updateAccess,
          onInvite: (email, platformRole, tenantId, tenantRole) async {
            _emailController.text = email;
            _platformRole = platformRole;
            _tenantId = tenantId;
            _tenantRole = tenantRole;
            await _sendInvitation();
          },
          onAction: (action, title, message) => _confirmUserAction(
            user ?? <String, dynamic>{},
            action,
            title,
            message,
          ),
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
      transitionDuration: const Duration(milliseconds: 220),
    );
  }
}

class _UserSidePanel extends StatefulWidget {
  const _UserSidePanel({
    required this.user,
    required this.tenants,
    required this.onSavePermissions,
    required this.onInvite,
    required this.onAction,
  });

  final Map<String, dynamic>? user;
  final List<Map<String, dynamic>> tenants;
  final Future<void> Function({
    required String userId,
    required String? platformRole,
    required List<Map<String, String>> tenantAccess,
  })
  onSavePermissions;
  final Future<void> Function(
    String email,
    String? platformRole,
    String? tenantId,
    String tenantRole,
  )
  onInvite;
  final Future<bool> Function(String action, String title, String message)
  onAction;

  @override
  State<_UserSidePanel> createState() => _UserSidePanelState();
}

class _UserSidePanelState extends State<_UserSidePanel> {
  int _tab = 0;
  final _emailController = TextEditingController();
  late bool _disabled = widget.user?['is_disabled'] as bool? ?? false;
  bool get _isNew => widget.user == null;

  @override
  void initState() {
    super.initState();
    final user = widget.user;
    _emailController.text = user?['email'] as String? ?? '';
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return Material(
      elevation: 16,
      color: Theme.of(context).colorScheme.surface,
      child: SizedBox(
        width: MediaQuery.sizeOf(context).width > 900 ? 560 : double.infinity,
        height: double.infinity,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(
                  _isNew
                      ? 'Añadir usuario'
                      : user?['email'] as String? ?? 'Usuario',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              if (!_isNew) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 14, 28, 12),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      _PanelAction(
                        icon: Icons.key,
                        label: 'Restablecer contraseña',
                        onTap: () => widget.onAction(
                          'reset_password',
                          'Restablecer contraseña',
                          'Se enviará un enlace al correo del usuario.',
                        ),
                      ),
                      _PanelAction(
                        icon: _disabled ? Icons.check_circle : Icons.block,
                        label: _disabled
                            ? 'Activar usuario'
                            : 'Deshabilitar usuario',
                        onTap: () async {
                          final action = _disabled ? 'enable' : 'disable';
                          final completed = await widget.onAction(
                            action,
                            _disabled
                                ? 'Activar usuario'
                                : 'Deshabilitar usuario',
                            _disabled
                                ? 'El usuario podrá iniciar sesión nuevamente.'
                                : 'El usuario no podrá iniciar sesión.',
                          );
                          if (completed && mounted) {
                            setState(() => _disabled = !_disabled);
                          }
                        },
                      ),
                      _PanelAction(
                        icon: Icons.delete_outline,
                        label: 'Eliminar usuario',
                        onTap: () => widget.onAction(
                          'delete_user',
                          'Eliminar usuario',
                          'Esta acción elimina definitivamente la cuenta.',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Row(
                children: [
                  _PanelTab(
                    label: 'Detalles',
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                  _PanelTab(
                    label: 'Permisos',
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(28),
                  children: [
                    if (_tab == 0) _detailsTab(user) else _permissionsTab(user),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailsTab(Map<String, dynamic>? user) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Información del usuario',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _emailController,
          readOnly: !_isNew,
          decoration: const InputDecoration(
            labelText: 'Correo electrónico',
            border: OutlineInputBorder(),
          ),
        ),
        if (!_isNew) ...[
          const SizedBox(height: 18),
          _InfoLine(
            label: 'Tenant actual',
            value: user?['tenant_name'] as String? ?? 'Sin tenant',
          ),
          _InfoLine(
            label: 'Rol actual',
            value: user?['tenant_role'] as String? ?? 'Sin rol',
          ),
        ],
      ],
    );
  }

  Widget _permissionsTab(Map<String, dynamic>? user) {
    return _AccessUserCard(
      access: user ?? <String, dynamic>{},
      tenants: widget.tenants,
      onSave: widget.onSavePermissions,
      onInvite: widget.onInvite,
      isNew: _isNew,
    );
  }
}

class _PanelAction extends StatelessWidget {
  const _PanelAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onTap,
    icon: Icon(icon, size: 20),
    label: Text(label),
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    ),
  );
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Text(value),
      ],
    ),
  );
}

class _PanelTab extends StatelessWidget {
  const _PanelTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    ),
  );
}

class _AccessUserCard extends StatefulWidget {
  const _AccessUserCard({
    required this.access,
    required this.tenants,
    required this.onSave,
    required this.onInvite,
    required this.isNew,
  });

  final Map<String, dynamic> access;
  final List<Map<String, dynamic>> tenants;
  final Future<void> Function({
    required String userId,
    required String? platformRole,
    required List<Map<String, String>> tenantAccess,
  })
  onSave;
  final Future<void> Function(
    String email,
    String? platformRole,
    String? tenantId,
    String tenantRole,
  )
  onInvite;
  final bool isNew;

  @override
  State<_AccessUserCard> createState() => _AccessUserCardState();
}

class _AccessUserCardState extends State<_AccessUserCard> {
  final _newEmailController = TextEditingController();
  late String? _platformRole = widget.access['platform_role'] as String?;
  late final Map<String, String> _tenantRoles = {
    for (final item
        in (widget.access['tenant_access'] as List<dynamic>? ?? const []))
      (item as Map)['tenant_id'] as String:
          (item['tenant_role'] as String?) ?? 'supervisor',
  };
  bool _saving = false;

  @override
  void dispose() {
    _newEmailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.access['email'] as String? ?? 'Usuario';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.isNew) ...[
              TextField(
                controller: _newEmailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (!widget.isNew)
              Text(email, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _platformRole,
              decoration: const InputDecoration(
                labelText: 'Rol de plataforma',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Sin acceso a la plataforma'),
                ),
                DropdownMenuItem(
                  value: 'platform_admin',
                  child: Text('Administrador de plataforma'),
                ),
                DropdownMenuItem(
                  value: 'platform_support',
                  child: Text('Soporte de plataforma'),
                ),
              ],
              onChanged: (value) => setState(() => _platformRole = value),
            ),
            const SizedBox(height: 20),
            Text(
              'Tenants con permisos',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            const Text(
              'Selecciona una o varias empresas. El usuario podrá elegir '
              'una de ellas al entrar a ITONE.',
            ),
            const SizedBox(height: 8),
            ...widget.tenants.map((tenant) {
              final tenantId = tenant['id'] as String;
              final selected = _tenantRoles.containsKey(tenantId);
              return CheckboxListTile(
                value: selected,
                contentPadding: EdgeInsets.zero,
                title: Text(tenant['name'] as String),
                subtitle: selected
                    ? DropdownButton<String>(
                        value: _tenantRoles[tenantId],
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(
                            value: 'tenant_admin',
                            child: Text('Administrador del tenant'),
                          ),
                          DropdownMenuItem(
                            value: 'supervisor',
                            child: Text('Supervisor'),
                          ),
                          DropdownMenuItem(
                            value: 'operator',
                            child: Text('Agente'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _tenantRoles[tenantId] = value);
                          }
                        },
                      )
                    : const Text('Sin acceso'),
                onChanged: (value) => setState(() {
                  if (value == true) {
                    if (widget.isNew) _tenantRoles.clear();
                    _tenantRoles[tenantId] = 'supervisor';
                  } else {
                    _tenantRoles.remove(tenantId);
                  }
                }),
              );
            }),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        if (widget.isNew) {
                          await widget.onInvite(
                            _newEmailController.text.trim().toLowerCase(),
                            _platformRole,
                            _tenantRoles.isEmpty
                                ? null
                                : _tenantRoles.keys.first,
                            _tenantRoles.isEmpty
                                ? 'supervisor'
                                : _tenantRoles.values.first,
                          );
                        } else {
                          await widget.onSave(
                            userId: widget.access['user_id'] as String,
                            platformRole: _platformRole,
                            tenantAccess: _tenantRoles.entries
                                .map(
                                  (entry) => {
                                    'tenant_id': entry.key,
                                    'tenant_role': entry.value,
                                  },
                                )
                                .toList(),
                          );
                        }
                        if (mounted) setState(() => _saving = false);
                      },
                icon: const Icon(Icons.save),
                label: Text(_saving ? 'Guardando...' : 'Guardar permisos'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PasswordSetupPage extends StatefulWidget {
  const PasswordSetupPage({
    super.key,
    this.auth,
    this.isRecovery = false,
    this.onRecoveryComplete,
  });

  final GoTrueClient? auth;
  final bool isRecovery;
  final VoidCallback? onRecoveryComplete;

  @override
  State<PasswordSetupPage> createState() => _PasswordSetupPageState();
}

class _PasswordSetupPageState extends State<PasswordSetupPage> {
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  bool _saving = false;
  String? _error;
  GoTrueClient get _auth => widget.auth ?? Supabase.instance.client.auth;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final password = _passwordController.text;
    if (password.length < 8) {
      setState(
        () => _error = 'La contraseña debe tener al menos 8 caracteres.',
      );
      return;
    }

    if (password != _confirmationController.text) {
      setState(() => _error = 'Las contraseñas no coinciden.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final user = _auth.currentUser!;
      await _auth.updateUser(
        UserAttributes(
          password: password,
          data: {...?user.userMetadata, 'must_set_password': false},
        ),
      );
      await _auth.refreshSession();
      if (!mounted) return;
      if (widget.onRecoveryComplete case final complete?) {
        complete();
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const TenantRouter()),
        );
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = 'No fue posible guardar la contraseña.\n$error',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.isRecovery) FutureBuilder<Map<String, dynamic>?>(
                  future: Supabase.instance.client
                      .from('user_profiles')
                      .select('full_name')
                      .eq(
                        'user_id',
                        Supabase.instance.client.auth.currentUser?.id ?? '',
                      )
                      .maybeSingle()
                      .then(
                        (row) =>
                            row == null ? null : Map<String, dynamic>.from(row),
                      ),
                  builder: (context, snapshot) {
                    final email =
                        Supabase.instance.client.auth.currentUser?.email ?? '';
                    final name =
                        snapshot.data?['full_name'] as String? ??
                        email.split('@').first;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        'Bienvenido, ${name.isEmpty ? 'usuario' : name}',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    );
                  },
                ),
                Text(
                  widget.isRecovery
                      ? 'Restablece tu contraseña'
                      : 'Configura tu contraseña',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  widget.isRecovery
                      ? 'Elige una nueva contraseña para tu cuenta.'
                      : 'Este es tu primer acceso a ITONE. Define una contraseña para continuar.',
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Nueva contraseña',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _confirmationController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirmar contraseña',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(_error!, style: TextStyle(color: Colors.red[700])),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Guardando...' : 'Continuar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isRegistration = true;
  bool _loading = false;
  String? _message;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });

    try {
      final auth = Supabase.instance.client.auth;
      if (_isRegistration) {
        final response = await auth.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
        if (!mounted) return;
        setState(() {
          _message = response.session == null
              ? 'Revisa tu correo para confirmar la cuenta. Después podrás iniciar sesión.'
              : 'Cuenta creada. Ahora configura tu empresa.';
        });
      } else {
        await auth.signInWithPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No fue posible completar la operación.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _isRegistration ? 'Crea tu empresa' : 'Ingresa a ITONE';
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'ITONE',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value != null && value.contains('@')
                        ? null
                        : 'Escribe un correo válido',
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Contraseña',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value != null && value.length >= 8
                        ? null
                        : 'Usa al menos 8 caracteres',
                  ),
                  const SizedBox(height: 24),
                  if (_error != null)
                    Text(_error!, style: TextStyle(color: Colors.red[700])),
                  if (_message != null)
                    Text(_message!, style: TextStyle(color: Colors.green[700])),
                  if (_error != null || _message != null)
                    const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _loading ? null : _submit,
                    child: Text(
                      _loading
                          ? 'Procesando...'
                          : _isRegistration
                          ? 'Crear cuenta'
                          : 'Iniciar sesión',
                    ),
                  ),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () => setState(() {
                            _isRegistration = !_isRegistration;
                            _error = null;
                            _message = null;
                          }),
                    child: Text(
                      _isRegistration
                          ? 'Ya tengo una cuenta'
                          : 'Crear una cuenta empresarial',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TenantOnboardingPage extends StatefulWidget {
  const TenantOnboardingPage({super.key});

  @override
  State<TenantOnboardingPage> createState() => _TenantOnboardingPageState();
}

class _TenantOnboardingPageState extends State<TenantOnboardingPage> {
  final _nameController = TextEditingController();
  final _slugController = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _slugController.dispose();
    super.dispose();
  }

  Future<String> _tenantIdForSlug(String slug) async {
    final tenant = await Supabase.instance.client
        .from('tenants')
        .select('id')
        .eq('slug', slug)
        .single();
    return tenant['id'] as String;
  }

  Future<void> _createTenant() async {
    final name = _nameController.text.trim();
    final slug = _slugController.text.trim().toLowerCase();
    if (name.isEmpty || !RegExp(r'^[a-z0-9-]{3,40}$').hasMatch(slug)) {
      setState(
        () => _error = 'Indica el nombre y un identificador de 3 a 40 caracteres (a-z, 0-9 o -).',
      );
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.rpc(
        'create_tenant_for_current_user',
        params: {'p_name': name, 'p_slug': slug},
      );
      if (mounted) {
        final tenantId = await _tenantIdForSlug(slug);
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => TenantWorkspacePage(
              membership: {'tenant_id': tenantId, 'role': 'tenant_admin'},
            ),
          ),
        );
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No fue posible crear la empresa.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Configuración inicial'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: () => Supabase.instance.client.auth.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Configura tu empresa',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Este será el espacio aislado donde gestionarás usuarios y operaciones.',
                ),
                const SizedBox(height: 28),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de la empresa',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _slugController,
                  decoration: const InputDecoration(
                    labelText: 'Identificador de empresa',
                    hintText: 'mi-empresa',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                if (_error != null)
                  Text(_error!, style: TextStyle(color: Colors.red[700])),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _loading ? null : _createTenant,
                  child: Text(_loading ? 'Creando...' : 'Crear empresa'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TenantWorkspacePage extends StatelessWidget {
  const TenantWorkspacePage({super.key, required this.membership});

  final Map<String, dynamic> membership;

  Future<Map<String, dynamic>> _tenant() async {
    final client = Supabase.instance.client;
    final role = await client.rpc(
      'current_tenant_role',
      params: {'p_tenant_id': membership['tenant_id']},
    ) as String?;
    if (role == null) {
      throw const AuthException(
        'Tu acceso a esta empresa está desactivado o fue retirado.',
      );
    }
    final tenant = await client
        .from('tenants')
        .select(
          'id, name, slug, sector, logo_url, language, timezone, created_at',
        )
        .eq('id', membership['tenant_id'])
        .single();
    return {...tenant, '_current_role': role};
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _tenant(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return ErrorPage(
            message:
                'No fue posible cargar los datos de la empresa.\n${snapshot.error}',
            onRetry: () => (context as Element).markNeedsBuild(),
          );
        }
        final tenant = snapshot.data!;
        return TenantOperationsShell(
          initialMembership: {
            ...membership,
            'role': tenant['_current_role'],
            'tenants': tenant,
          },
        );
      },
    );
  }
}

class TenantOperationsShell extends StatefulWidget {
  const TenantOperationsShell({super.key, required this.initialMembership});

  final Map<String, dynamic> initialMembership;

  @override
  State<TenantOperationsShell> createState() => _TenantOperationsShellState();
}

class _TenantOperationsShellState extends State<TenantOperationsShell> {
  late Map<String, dynamic> _activeMembership = widget.initialMembership;
  int _selectedIndex = 0;
  bool _sidebarCollapsed = false;
  bool _flowFullscreen = false;
  ({String accountId, String conversationId})? _validationConversation;
  int _conversationOpenRequest = 0;
  String _presence = 'available';
  List<Map<String, dynamic>> _notifications = [];
  RealtimeChannel? _notificationsChannel;
  Timer? _accessTimer;
  bool _checkingAccess = false;
  bool _accessUnavailable = false;
  String? _accessError;
  late Future<List<Map<String, dynamic>>> _memberships = _loadMemberships();
  late final Future<Map<String, dynamic>?> _profile = _loadProfile();

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
    _subscribeToNotifications();
    _accessTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshAccess(),
    );
  }

  @override
  void dispose() {
    final channel = _notificationsChannel;
    if (channel != null) _client.removeChannel(channel);
    _accessTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshAccess() async {
    if (_checkingAccess) return;
    _checkingAccess = true;
    final tenantId = _activeMembership['tenant_id'];
    try {
      final role = await _client.rpc(
        'current_tenant_role',
        params: {'p_tenant_id': tenantId},
      ) as String?;
      if (!mounted || tenantId != _activeMembership['tenant_id']) return;
      setState(() {
        _accessUnavailable = role == null;
        _accessError = role == null
            ? 'Tu acceso a esta empresa está desactivado o fue retirado.'
            : null;
        if (role != null && role != _role) {
          _activeMembership = {..._activeMembership, 'role': role};
          _selectedIndex = 0;
          _memberships = _loadMemberships();
        }
      });
    } catch (error) {
      if (mounted && tenantId == _activeMembership['tenant_id']) {
        setState(() {
          _accessUnavailable = true;
          _accessError = 'No fue posible verificar tu acceso. $error';
        });
      }
    } finally {
      _checkingAccess = false;
    }
  }

  Future<void> _loadNotifications() async {
    try {
      final rows = await _client
          .from('notifications')
          .select('id, type, title, body, data, read_at, created_at')
          .eq('tenant_id', _activeMembership['tenant_id'])
          .eq('recipient_user_id', _client.auth.currentUser!.id)
          .order('created_at', ascending: false)
          .limit(30);
      if (mounted) {
        setState(() {
          _notifications = (rows as List)
              .map((row) => Map<String, dynamic>.from(row as Map))
              .toList();
        });
      }
    } on PostgrestException {
      // Notifications are optional and must not block the workspace.
    }
  }

  void _subscribeToNotifications() {
    _notificationsChannel = _client
        .channel('tenant-notifications-${_activeMembership['tenant_id']}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_user_id',
            value: _client.auth.currentUser?.id,
          ),
          callback: (payload) {
            final notification = Map<String, dynamic>.from(payload.newRecord);
            if (!mounted) return;
            setState(() => _notifications = [
              notification,
              ..._notifications,
            ]);
            BrowserNotifications.show(
              title: notification['title'] as String? ?? 'ITONE',
              body: notification['body'] as String? ?? '',
            );
          },
        )
        .subscribe();
  }

  Future<Map<String, dynamic>?> _loadProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return null;
    final row = await Supabase.instance.client
        .from('user_profiles')
        .select('full_name, avatar_url')
        .eq('user_id', user.id)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<List<Map<String, dynamic>>> _loadMemberships() async {
    final rows = await Supabase.instance.client
        .from('tenant_memberships')
        .select(
          'tenant_id, role, tenants(id, name, slug, sector, logo_url, language, timezone)',
        )
        .eq('user_id', Supabase.instance.client.auth.currentUser!.id)
        .eq('is_active', true);
    final memberships = List<Map<String, dynamic>>.from(
      rows.map((row) => Map<String, dynamic>.from(row)),
    );
    return memberships;
  }

  String get _role => _activeMembership['role'] as String? ?? 'operator';

  List<_TenantModule> get _modules => [
    const _TenantModule('Dashboard', Icons.dashboard_outlined),
    const _TenantModule('Clientes', Icons.people_outline),
    const _TenantModule('WhatsApp Business', Icons.chat_outlined),
    if (_role != 'operator')
      const _TenantModule('Automatizaciones', Icons.account_tree_outlined),
    const _TenantModule('Tickets', Icons.confirmation_number_outlined),
    const _TenantModule('Agenda', Icons.calendar_month_outlined),
    if (_role != 'operator')
      const _TenantModule('Reportes', Icons.bar_chart_outlined),
    if (_role == 'tenant_admin')
      const _TenantModule(
        'Usuarios y permisos',
        Icons.manage_accounts_outlined,
      ),
    if (_role == 'tenant_admin')
      const _TenantModule('Configuración', Icons.settings_outlined),
  ];

  void _changeTenant(Map<String, dynamic> membership) {
    setState(() {
      _activeMembership = membership;
      _selectedIndex = 0;
      _accessUnavailable = false;
      _accessError = null;
      _validationConversation = null;
      _conversationOpenRequest++;
    });
    _refreshAccess();
  }

  void _openValidationConversation(HumanValidation item) {
    _openConversation(item.accountId, item.conversationId);
  }

  void _openConversation(String accountId, String conversationId) {
    setState(() {
      _validationConversation = (accountId: accountId, conversationId: conversationId);
      _conversationOpenRequest++;
      _selectedIndex = _modules.indexWhere((module) => module.label == 'WhatsApp Business');
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_accessUnavailable) {
      return Scaffold(
        appBar: AppBar(title: const Text('Acceso a la empresa')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 48),
                const SizedBox(height: 16),
                Text(_accessError ?? 'Acceso no disponible.'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _refreshAccess,
                  child: const Text('Reintentar'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const AuthGate()),
                    (_) => false,
                  ),
                  child: const Text('Volver a mis espacios'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final tenant = _activeMembership['tenants'] as Map<String, dynamic>;
    final modules = _modules;
    final flowFullscreen = _flowFullscreen &&
        modules[_selectedIndex].label == 'Automatizaciones';
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: flowFullscreen ? null : AppBar(
        leading: IconButton(
          tooltip: 'Regresar',
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
          icon: const Icon(Icons.arrow_back),
        ),
        title: Row(
          children: [
            if (_sidebarCollapsed) ...[
              _TenantBrand(tenant: tenant, height: 38),
              const SizedBox(width: 16),
            ],
            FutureBuilder<Map<String, dynamic>?>(
              future: _profile,
              builder: (context, snapshot) {
                final email =
                    Supabase.instance.client.auth.currentUser?.email ?? '';
                final name =
                    snapshot.data?['full_name'] as String? ??
                    email.split('@').first;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Bienvenido, ${name.isEmpty ? 'usuario' : name}',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      tenant['name'] as String,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: Colors.black54),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        actions: [
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _memberships,
            builder: (context, snapshot) {
              final memberships = snapshot.data ?? const [];
              if (memberships.length < 2) return const SizedBox.shrink();
              return PopupMenuButton<String>(
                tooltip: 'Cambiar empresa',
                icon: const Icon(Icons.swap_horiz),
                onSelected: (tenantId) {
                  final selected = memberships.firstWhere(
                    (item) => item['tenant_id'] == tenantId,
                  );
                  _changeTenant(selected);
                },
                itemBuilder: (context) => memberships.map((item) {
                  final itemTenant = item['tenants'] as Map<String, dynamic>;
                  return PopupMenuItem(
                    value: item['tenant_id'] as String,
                    child: Text(itemTenant['name'] as String),
                  );
                }).toList(),
              );
            },
          ),
          ValidationQueueButton(
            key: ValueKey('validations-${_activeMembership['tenant_id']}-$_role'),
            tenantId: _activeMembership['tenant_id'] as String,
            onOpenConversation: _openValidationConversation,
          ),
          _NotificationBell(
            notifications: _notifications,
            onRefresh: _loadNotifications,
            onRequestPermission: BrowserNotifications.requestPermission,
            onMarkRead: (notification) async {
              await _client
                  .from('notifications')
                  .update({'read_at': DateTime.now().toUtc().toIso8601String()})
                  .eq('id', notification['id']);
              await _loadNotifications();
            },
          ),
          FutureBuilder<Map<String, dynamic>?>(
            future: _profile,
            builder: (context, snapshot) => _UserPresenceMenu(
              profile: snapshot.data,
              role: _role,
              presence: _presence,
              onPresenceChanged: (presence) {
                setState(() => _presence = presence);
              },
              onLogout: () => Supabase.instance.client.auth.signOut(),
            ),
          ),
        ],
      ),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Visibility(
            visible: !flowFullscreen,
            child: _TenantSidebar(
            tenant: tenant,
            modules: modules,
            selectedIndex: _selectedIndex,
            role: _role,
            collapsed: _sidebarCollapsed,
            onToggle: () => setState(() {
              _sidebarCollapsed = !_sidebarCollapsed;
            }),
            onSelected: (index) => setState(() => _selectedIndex = index),
            onLogout: () => Supabase.instance.client.auth.signOut(),
            ),
          ),
          Expanded(
            child: _TenantModuleContent(
              module: modules[_selectedIndex],
              tenant: tenant,
              role: _role,
              validationConversation: _validationConversation,
              conversationOpenRequest: _conversationOpenRequest,
              flowFullscreen: flowFullscreen,
              onToggleFlowFullscreen: () => setState(() {
                _flowFullscreen = !_flowFullscreen;
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _TenantSidebar extends StatelessWidget {
  const _TenantSidebar({
    required this.tenant,
    required this.modules,
    required this.selectedIndex,
    required this.role,
    required this.collapsed,
    required this.onToggle,
    required this.onSelected,
    required this.onLogout,
  });

  final Map<String, dynamic> tenant;
  final List<_TenantModule> modules;
  final int selectedIndex;
  final String role;
  final bool collapsed;
  final VoidCallback onToggle;
  final ValueChanged<int> onSelected;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      width: collapsed ? 76 : 248,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(collapsed ? 12 : 20, 20, 12, 18),
            child: collapsed
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      tooltip: 'Expandir menú',
                      onPressed: onToggle,
                      icon: const Icon(Icons.menu),
                    ),
                  )
                : Row(
                    children: [
                      IconButton(
                        tooltip: 'Contraer menú',
                        onPressed: onToggle,
                        icon: const Icon(Icons.menu),
                      ),
                      const SizedBox(width: 4),
                      _TenantBrand(tenant: tenant, height: 42),
                    ],
                  ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
              children: [
                if (!collapsed) _SidebarLabel(text: 'OPERACIONES'),
                for (var index = 0; index < modules.length; index++)
                  _SidebarItem(
                    module: modules[index],
                    selected: index == selectedIndex,
                    primary: primary,
                    collapsed: collapsed,
                    onTap: () => onSelected(index),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          ListTile(
            dense: true,
            leading: const Icon(Icons.logout_outlined, size: 20),
            title: collapsed ? null : const Text('Cerrar sesión'),
            onTap: onLogout,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: collapsed
                ? const SizedBox.shrink()
                : Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${_roleLabel(role)} · ${tenant['slug']}',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: Colors.black45),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SidebarLabel extends StatelessWidget {
  const _SidebarLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          letterSpacing: 1.1,
          color: Colors.black45,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.module,
    required this.selected,
    required this.primary,
    required this.collapsed,
    required this.onTap,
  });

  final _TenantModule module;
  final bool selected;
  final Color primary;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        dense: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        selected: selected,
        selectedTileColor: primary.withValues(alpha: 0.1),
        selectedColor: primary,
        leading: Icon(module.icon, size: 21),
        title: collapsed
            ? null
            : Text(
                module.label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
        contentPadding: EdgeInsets.symmetric(horizontal: collapsed ? 16 : 12),
        minLeadingWidth: collapsed ? 0 : null,
        horizontalTitleGap: collapsed ? 0 : 8,
        onTap: onTap,
      ),
    );
  }
}

class _TenantModule {
  const _TenantModule(this.label, this.icon);

  final String label;
  final IconData icon;
}

String _roleLabel(String role) {
  switch (role) {
    case 'tenant_admin':
      return 'Administrador';
    case 'supervisor':
      return 'Supervisor';
    default:
      return 'Agente';
  }
}

class _TenantModuleContent extends StatelessWidget {
  const _TenantModuleContent({
    required this.module,
    required this.tenant,
    required this.role,
    required this.flowFullscreen,
    required this.onToggleFlowFullscreen,
    this.validationConversation,
    this.conversationOpenRequest = 0,
  });

  final _TenantModule module;
  final Map<String, dynamic> tenant;
  final String role;
  final bool flowFullscreen;
  final VoidCallback onToggleFlowFullscreen;
  final ({String accountId, String conversationId})? validationConversation;
  final int conversationOpenRequest;

  @override
  Widget build(BuildContext context) {
    final isDashboard = module.label == 'Dashboard';
    final isWhatsApp = module.label == 'WhatsApp Business';
    final isUsers = module.label == 'Usuarios y permisos';
    final isAutomations = module.label == 'Automatizaciones';
    if (isWhatsApp) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: _WhatsAppBusinessInbox(
          key: ValueKey('${tenant['id']}-$conversationOpenRequest'),
          tenantId: tenant['id'] as String,
          initialAccountId: validationConversation?.accountId,
          initialConversationId: validationConversation?.conversationId,
        ),
      );
    }
    if (isAutomations) {
      return FlowBuilder(
        key: ValueKey(tenant['id']),
        tenantId: tenant['id'] as String,
        canEdit: role == 'tenant_admin',
        fullscreen: flowFullscreen,
        onToggleFullscreen: onToggleFlowFullscreen,
      );
    }
    if (module.label == 'Configuración') {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              module.label,
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _TenantConfiguration(
                tenant: tenant,
                role: role,
                onSaved: (sector) {
                  tenant['sector'] = sector;
                },
                onLogoSaved: (logoUrl) {
                  tenant['logo_url'] = logoUrl;
                },
              ),
            ),
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: EdgeInsets.all(constraints.maxWidth > 900 ? 32 : 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  module.label,
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  isDashboard
                      ? 'Resumen operativo de ${tenant['name']}.'
                      : isUsers
                      ? 'Administra el equipo y su acceso a ${tenant['name']}.'
                      : isAutomations
                      ? 'Prueba respuestas automáticas sin enviar mensajes reales.'
                      : module.label == 'Agenda'
                      ? 'Citas de ${tenant['name']} desde el origen configurado.'
                      : 'Módulo preparado para ${tenant['name']}.',
                ),
                const SizedBox(height: 28),
                if (isDashboard && tenant['sector'] == 'ips')
                  role == 'operator'
                      ? const _IpsAgentDashboard()
                      : const _IpsDashboard()
                else if (isDashboard) ...[
                  _OperationsDashboard(tenantName: tenant['name'] as String),
                ],
                if (module.label == 'Clientes') const _DemoClientsPage(),
                if (module.label == 'Tickets') const _DemoTicketsPage(),
                if (module.label == 'Agenda')
                  AgendaPage(
                    key: ValueKey('agenda-${tenant['id']}'),
                    tenantId: tenant['id'] as String,
                    canConfigure: role == 'tenant_admin',
                  ),
                if (module.label == 'Reportes') const _DemoReportsPage(),
                if (isUsers)
                  TenantUsersPanel(
                    key: ValueKey(tenant['id']),
                    tenantId: tenant['id'] as String,
                    tenantName: tenant['name'] as String,
                  ),
                if (!isDashboard &&
                    !isWhatsApp &&
                    !isUsers &&
                    !isAutomations &&
                    module.label != 'Configuración' &&
                    module.label != 'Clientes' &&
                    module.label != 'Tickets' &&
                    module.label != 'Agenda' &&
                    module.label != 'Reportes')
                  Card(
                    child: ListTile(
                      leading: Icon(module.icon),
                      title: Text(
                        isDashboard
                            ? 'Bienvenido al centro de operaciones'
                            : isWhatsApp
                            ? 'Bandeja de WhatsApp Business'
                            : 'Este módulo estará disponible próximamente',
                      ),
                      subtitle: Text(
                        isDashboard
                            ? 'Rol actual: ${_roleLabel(role)}. Usa el menú lateral para navegar.'
                            : isWhatsApp
                            ? 'Administra tus conversaciones y contactos desde un solo lugar.'
                            : 'La estructura de permisos ya está preparada para este módulo.',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OperationsDashboard extends StatelessWidget {
  const _OperationsDashboard({required this.tenantName});

  final String tenantName;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _DemoModeBanner(),
        const SizedBox(height: 16),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: const [
            _MetricCard(
              title: 'Clientes activos',
              value: '24',
              icon: Icons.people_outline,
            ),
            _MetricCard(
              title: 'Conversaciones pendientes',
              value: '8',
              icon: Icons.chat_outlined,
            ),
            _MetricCard(
              title: 'Tickets abiertos',
              value: '12',
              icon: Icons.confirmation_number_outlined,
            ),
            _MetricCard(
              title: 'Actividades de hoy',
              value: '16',
              icon: Icons.today_outlined,
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _RecentActivityCard(tenantName: tenantName)),
            const SizedBox(width: 16),
            const Expanded(child: _SlaSummaryCard()),
          ],
        ),
      ],
    );
  }
}

class _DemoModeBanner extends StatelessWidget {
  const _DemoModeBanner();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: colors.primaryContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.auto_awesome_outlined, color: colors.primary),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Modo demostración activo',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Estos registros son ejemplos para explorar ITONE. '
                    'Los datos reales de tu empresa aparecerán al operar los módulos.',
                  ),
                ],
              ),
            ),
            OutlinedButton.icon(
              onPressed: null,
              icon: Icon(Icons.info_outline),
              label: Text('Datos de ejemplo'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentActivityCard extends StatelessWidget {
  const _RecentActivityCard({required this.tenantName});

  final String tenantName;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Actividad reciente',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            _ActivityRow(
              icon: Icons.chat_bubble_outline,
              color: Colors.green,
              title: 'Nueva conversación de Carlos Rodríguez',
              subtitle: 'WhatsApp · Hace 8 minutos',
            ),
            _ActivityRow(
              icon: Icons.confirmation_number_outlined,
              color: Colors.orange,
              title: 'Ticket #1042 asignado a Ana Martínez',
              subtitle: 'Soporte · Hace 21 minutos',
            ),
            _ActivityRow(
              icon: Icons.person_add_alt_outlined,
              color: Colors.blue,
              title: 'Nuevo cliente agregado a $tenantName',
              subtitle: 'Clientes · Hace 42 minutos',
            ),
            _ActivityRow(
              icon: Icons.calendar_month_outlined,
              color: Colors.deepPurple,
              title: 'Cita de seguimiento confirmada',
              subtitle: 'Agenda · Hoy, 3:00 p. m.',
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.12),
        foregroundColor: color,
        child: Icon(icon, size: 20),
      ),
      title: Text(title),
      subtitle: Text(subtitle),
    );
  }
}

class _SlaSummaryCard extends StatelessWidget {
  const _SlaSummaryCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Resumen de operación',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 18),
            const _ProgressRow(
              label: 'SLA cumplido',
              value: '92%',
              progress: 0.92,
              color: Colors.green,
            ),
            const _ProgressRow(
              label: 'Primera respuesta',
              value: '7 min',
              progress: 0.72,
              color: Colors.blue,
            ),
            const _ProgressRow(
              label: 'Tickets resueltos',
              value: '78%',
              progress: 0.78,
              color: Colors.deepPurple,
            ),
            const SizedBox(height: 12),
            const Text(
              'Configura reglas y horarios desde Configuración → WhatsApp → SLA.',
              style: TextStyle(color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow({
    required this.label,
    required this.value,
    required this.progress,
    required this.color,
  });

  final String label;
  final String value;
  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 7),
          LinearProgressIndicator(
            value: progress,
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
            color: color,
            backgroundColor: color.withValues(alpha: 0.12),
          ),
        ],
      ),
    );
  }
}

class _DemoClientsPage extends StatelessWidget {
  const _DemoClientsPage();

  static const _clients = [
    ('Carlos Rodríguez', 'carlos.rodriguez@email.com', 'Activo', '24 sep 2026'),
    ('María González', 'maria.gonzalez@email.com', 'Activo', '23 sep 2026'),
    ('Andrés Martínez', 'andres.martinez@email.com', 'Pendiente', '22 sep 2026'),
    ('Laura Pérez', 'laura.perez@email.com', 'Activo', '20 sep 2026'),
    ('Sofía Ramírez', 'sofia.ramirez@email.com', 'Inactivo', '18 sep 2026'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _DemoModeBanner(),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Directorio de clientes',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: null,
                      icon: const Icon(Icons.filter_list),
                      label: const Text('Filtros'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: null,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Nuevo cliente'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              for (final client in _clients)
                ListTile(
                  leading: CircleAvatar(child: Text(client.$1.substring(0, 1))),
                  title: Text(client.$1),
                  subtitle: Text(client.$2),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Chip(
                        label: Text(client.$3),
                        visualDensity: VisualDensity.compact,
                        side: BorderSide.none,
                      ),
                      Text(client.$4, style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DemoTicketsPage extends StatelessWidget {
  const _DemoTicketsPage();

  static const _tickets = [
    ('#1042', 'Solicitud de soporte técnico', 'Carlos Rodríguez', 'Alta', 'En progreso'),
    ('#1041', 'Confirmación de cita', 'María González', 'Media', 'Esperando cliente'),
    ('#1040', 'Actualización de datos', 'Andrés Martínez', 'Baja', 'Nuevo'),
    ('#1039', 'Falla en el servicio', 'Laura Pérez', 'Alta', 'Resuelto'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _DemoModeBanner(),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Mesa de servicio',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: null,
                      icon: const Icon(Icons.view_kanban_outlined),
                      label: const Text('Vista Kanban'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: null,
                      icon: const Icon(Icons.add),
                      label: const Text('Nuevo ticket'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              for (final ticket in _tickets)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: ticket.$4 == 'Alta'
                        ? Colors.red.withValues(alpha: 0.12)
                        : Colors.blue.withValues(alpha: 0.12),
                    child: Icon(
                      Icons.confirmation_number_outlined,
                      color: ticket.$4 == 'Alta' ? Colors.red : Colors.blue,
                    ),
                  ),
                  title: Text('${ticket.$1} · ${ticket.$2}'),
                  subtitle: Text('${ticket.$3} · Prioridad ${ticket.$4}'),
                  trailing: Chip(
                    label: Text(ticket.$5),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide.none,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DemoReportsPage extends StatelessWidget {
  const _DemoReportsPage();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _DemoModeBanner(),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              child: _ReportCard(
                title: 'Conversaciones por canal',
                icon: Icons.forum_outlined,
                values: [('WhatsApp', '68%', Colors.green), ('Correo', '20%', Colors.blue), ('Portal', '12%', Colors.deepPurple)],
              ),
            ),
            const SizedBox(width: 16),
            const Expanded(
              child: _ReportCard(
                title: 'Tickets por estado',
                icon: Icons.confirmation_number_outlined,
                values: [('Resueltos', '58%', Colors.green), ('En progreso', '27%', Colors.orange), ('Nuevos', '15%', Colors.blue)],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const Text('Exportar reportes'),
            subtitle: const Text('Genera informes CSV o PDF para tu equipo.'),
            trailing: OutlinedButton(
              onPressed: null,
              child: const Text('Próximamente'),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.title,
    required this.icon,
    required this.values,
  });

  final String title;
  final IconData icon;
  final List<(String, String, Color)> values;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 18),
            for (final value in values)
              _ProgressRow(
                label: value.$1,
                value: value.$2,
                progress: double.parse(value.$2.replaceAll('%', '')) / 100,
                color: value.$3,
              ),
          ],
        ),
      ),
    );
  }
}

class _NotificationBell extends StatelessWidget {
  const _NotificationBell({
    required this.notifications,
    required this.onRefresh,
    required this.onRequestPermission,
    required this.onMarkRead,
  });

  final List<Map<String, dynamic>> notifications;
  final Future<void> Function() onRefresh;
  final Future<bool> Function() onRequestPermission;
  final Future<void> Function(Map<String, dynamic>) onMarkRead;

  @override
  Widget build(BuildContext context) {
    final unread = notifications.where((item) => item['read_at'] == null).length;
    return PopupMenuButton<void>(
      tooltip: 'Notificaciones',
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text(unread > 99 ? '99+' : '$unread'),
        child: const Icon(Icons.notifications_none_outlined),
      ),
      itemBuilder: (context) => [
        PopupMenuItem<void>(
          enabled: false,
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Notificaciones',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh, size: 18),
              ),
            ],
          ),
        ),
        PopupMenuItem<void>(
          enabled: false,
          child: OutlinedButton.icon(
            onPressed: () async {
              final granted = await onRequestPermission();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      granted
                          ? 'Notificaciones del navegador activadas.'
                          : 'No se concedió el permiso del navegador.',
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.web),
            label: const Text('Activar notificaciones del navegador'),
          ),
        ),
        if (notifications.isEmpty)
          const PopupMenuItem<void>(
            enabled: false,
            child: Text('No tienes notificaciones nuevas.'),
          ),
        for (final notification in notifications.take(8))
          PopupMenuItem<void>(
            onTap: () => onMarkRead(notification),
            child: SizedBox(
              width: 350,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  notification['read_at'] == null
                      ? Icons.circle
                      : Icons.circle_outlined,
                  size: 12,
                  color: notification['read_at'] == null
                      ? Theme.of(context).colorScheme.primary
                      : Colors.black38,
                ),
                title: Text(notification['title'] as String? ?? 'ITONE'),
                subtitle: Text(
                  notification['body'] as String? ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _UserPresenceMenu extends StatelessWidget {
  const _UserPresenceMenu({
    required this.profile,
    required this.role,
    required this.presence,
    required this.onPresenceChanged,
    required this.onLogout,
  });

  final Map<String, dynamic>? profile;
  final String role;
  final String presence;
  final ValueChanged<String> onPresenceChanged;
  final VoidCallback onLogout;

  static const _presenceLabels = {
    'available': 'Disponible',
    'away': 'Ausente',
    'busy': 'Ocupado',
  };

  static const _presenceColors = {
    'available': Colors.green,
    'away': Colors.orange,
    'busy': Colors.red,
  };

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final name = (profile?['full_name'] as String?)?.trim().isNotEmpty == true
        ? profile!['full_name'] as String
        : user?.email?.split('@').first ?? 'Usuario';
    final avatarUrl = profile?['avatar_url'] as String?;
    final color = _presenceColors[presence] ?? Colors.green;
    return PopupMenuButton<String>(
      tooltip: 'Perfil y estado',
      onSelected: (value) {
        if (value == 'logout') {
          onLogout();
        } else if (_presenceLabels.containsKey(value)) {
          onPresenceChanged(value);
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          child: Text(
            name,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const PopupMenuDivider(),
        ..._presenceLabels.entries.map(
          (entry) => CheckedPopupMenuItem(
            value: entry.key,
            checked: entry.key == presence,
            child: Row(
              children: [
                _PresenceDot(color: _presenceColors[entry.key]!),
                const SizedBox(width: 8),
                Text(entry.value),
              ],
            ),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'logout', child: Text('Cerrar sesión')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundImage: avatarUrl == null
                  ? null
                  : NetworkImage(avatarUrl),
              child: avatarUrl == null
                  ? Text(name.substring(0, 1).toUpperCase())
                  : null,
            ),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(name, overflow: TextOverflow.ellipsis),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _PresenceDot(color: color),
                      const SizedBox(width: 4),
                      Text(
                        _presenceLabels[presence] ?? 'Disponible',
                        style: TextStyle(fontSize: 12, color: color),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.keyboard_arrow_down),
          ],
        ),
      ),
    );
  }
}

class _PresenceDot extends StatelessWidget {
  const _PresenceDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _IpsDashboard extends StatelessWidget {
  const _IpsDashboard();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth > 1100
                ? (constraints.maxWidth - 80) / 5
                : constraints.maxWidth > 700
                ? (constraints.maxWidth - 16) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                _IpsMetricCard(
                  width: width,
                  title: 'Conversaciones activas',
                  value: '--',
                  change: 'Disponible cuando conectemos WhatsApp',
                  icon: Icons.chat,
                  color: Colors.green,
                ),
                _IpsMetricCard(
                  width: width,
                  title: 'Manejadas por IA',
                  value: '--',
                  change: 'Disponible cuando configuremos IA',
                  icon: Icons.smart_toy_outlined,
                  color: Colors.blue,
                ),
                _IpsMetricCard(
                  width: width,
                  title: 'Requieren intervención humana',
                  value: '--',
                  change: 'Disponible cuando existan conversaciones',
                  icon: Icons.person_outline,
                  color: Colors.orange,
                ),
                _IpsMetricCard(
                  width: width,
                  title: 'Citas agendadas hoy',
                  value: '--',
                  change: 'Disponible cuando configuremos agenda',
                  icon: Icons.calendar_month,
                  color: Colors.deepPurple,
                ),
                _IpsMetricCard(
                  width: width,
                  title: 'Tiempo promedio respuesta',
                  value: '--',
                  change: 'Disponible cuando existan atenciones',
                  icon: Icons.schedule,
                  color: Colors.teal,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _IpsAgentDashboard extends StatelessWidget {
  const _IpsAgentDashboard();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth > 700
                ? (constraints.maxWidth - 16) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                _IpsMetricCard(
                  width: width,
                  title: 'Mis chats pendientes',
                  value: '--',
                  change: 'Disponible cuando conectemos WhatsApp',
                  icon: Icons.chat_outlined,
                  color: Colors.blue,
                ),
                _IpsMetricCard(
                  width: width,
                  title: 'Citas de hoy',
                  value: '--',
                  change: 'Disponible cuando configuremos agenda',
                  icon: Icons.calendar_month,
                  color: Colors.deepPurple,
                ),
                _IpsMetricCard(
                  width: width,
                  title: 'Tiempo de respuesta',
                  value: '--',
                  change: 'Aún sin datos',
                  icon: Icons.schedule,
                  color: Colors.teal,
                ),
                _IpsMetricCard(
                  width: width,
                  title: 'Atención humana',
                  value: '--',
                  change: 'Disponible cuando configuremos atención',
                  icon: Icons.person_outline,
                  color: Colors.green,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _IpsMetricCard extends StatelessWidget {
  const _IpsMetricCard({
    required this.width,
    required this.title,
    required this.value,
    required this.change,
    required this.icon,
    required this.color,
  });

  final double width;
  final String title;
  final String value;
  final String change;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: color.withValues(alpha: 0.15),
                    foregroundColor: color,
                    child: Icon(icon),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                value,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                change,
                style: TextStyle(
                  color: change.startsWith('-') ? Colors.red : Colors.green,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _tenantSectors = <String, String>{
  'general': 'General',
  'it_services': 'Servicios de TI',
  'ips': 'IPS / Salud',
  'logistics': 'Logística y transporte',
  'furniture_services': 'Servicios de Mueblería',
};

class _TenantBrand extends StatelessWidget {
  const _TenantBrand({required this.tenant, this.height = 30});

  final Map<String, dynamic> tenant;
  final double height;

  @override
  Widget build(BuildContext context) {
    final logoUrl = tenant['logo_url'] as String?;
    final brand = logoUrl == null
        ? Text(tenant['name'] as String)
        : Image.network(
            logoUrl,
            height: height,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => Text(tenant['name'] as String),
          );
    return brand;
  }
}

class _TenantConfiguration extends StatefulWidget {
  const _TenantConfiguration({
    required this.tenant,
    required this.role,
    required this.onSaved,
    required this.onLogoSaved,
  });

  final Map<String, dynamic> tenant;
  final String role;
  final ValueChanged<String> onSaved;
  final ValueChanged<String> onLogoSaved;

  @override
  State<_TenantConfiguration> createState() => _TenantConfigurationState();
}

class _TenantConfigurationState extends State<_TenantConfiguration> {
  final _nameController = TextEditingController();
  late String _sector = _tenantSectors.containsKey(widget.tenant['sector'])
      ? widget.tenant['sector'] as String
      : 'general';
  bool _saving = false;
  bool _uploading = false;
  bool _uploadingLogo = false;
  String? _avatarUrl;
  String? _message;
  late String _language = widget.tenant['language'] as String? ?? 'es';
  late String _timezone =
      widget.tenant['timezone'] as String? ?? 'America/Bogota';
  int _settingsTab = 0;
  bool _editingCompany = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    final row = await Supabase.instance.client
        .from('user_profiles')
        .select('full_name, avatar_url')
        .eq('user_id', user.id)
        .maybeSingle();
    if (mounted && row != null) {
      _nameController.text = row['full_name'] as String? ?? '';
      _avatarUrl = row['avatar_url'] as String?;
      setState(() {});
    }
  }

  Future<void> _saveProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    setState(() => _saving = true);
    try {
      await Supabase.instance.client.from('user_profiles').upsert({
        'user_id': user.id,
        'full_name': _nameController.text.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      });
      if (mounted) setState(() => _message = 'Información personal guardada.');
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickAvatar() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final path = '${user.id}/avatar.${file.name.split('.').last}';
      await Supabase.instance.client.storage
          .from('user-avatars')
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );
      final url = Supabase.instance.client.storage
          .from('user-avatars')
          .getPublicUrl(path);
      await Supabase.instance.client.from('user_profiles').upsert({
        'user_id': user.id,
        'avatar_url': url,
        'updated_at': DateTime.now().toIso8601String(),
      });
      if (mounted) {
        setState(() {
          _avatarUrl = '$url?updated=${DateTime.now().millisecondsSinceEpoch}';
          _message = 'Foto actualizada.';
        });
      }
    } on StorageException catch (error) {
      if (mounted) {
        setState(() => _message = 'Error de almacenamiento: ${error.message}');
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'No fue posible subir la foto. Revisa el bucket user-avatars.',
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickLogo() async {
    final tenantId = widget.tenant['id'] as String;
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    setState(() => _uploadingLogo = true);
    try {
      final bytes = await file.readAsBytes();
      final extension = file.name.split('.').last.toLowerCase();
      final path = '$tenantId/logo.$extension';
      await Supabase.instance.client.storage
          .from('tenant-logos')
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );
      final url = Supabase.instance.client.storage
          .from('tenant-logos')
          .getPublicUrl(path);
      await Supabase.instance.client
          .from('tenants')
          .update({'logo_url': url})
          .eq('id', tenantId);
      widget.onLogoSaved(
        '$url?updated=${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) setState(() => _message = 'Logo actualizado.');
    } on StorageException catch (error) {
      if (mounted) {
        setState(() => _message = 'Error de almacenamiento: ${error.message}');
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'No fue posible subir el logo.');
    } finally {
      if (mounted) setState(() => _uploadingLogo = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await Supabase.instance.client
          .from('tenants')
          .update({'sector': _sector})
          .eq('id', widget.tenant['id']);
      widget.onSaved(_sector);
      if (mounted) {
        setState(() => _message = 'Sector guardado correctamente.');
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'No fue posible guardar el sector.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveRegional() async {
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await Supabase.instance.client
          .from('tenants')
          .update({'language': _language, 'timezone': _timezone})
          .eq('id', widget.tenant['id']);
      widget.tenant['language'] = _language;
      widget.tenant['timezone'] = _timezone;
      if (mounted) {
        setState(() => _message = 'Preferencias regionales guardadas.');
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: SizedBox.expand(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: MediaQuery.sizeOf(context).width < 1000 ? 64 : 220,
              child: Material(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  children: [
                    for (final item in const [
                      ('General', 'Cuenta y empresa', Icons.tune),
                      ('Regional', 'Idioma y zona horaria', Icons.public),
                      (
                        'Integraciones',
                        'Conexiones externas',
                        Icons.hub_outlined,
                      ),
                      (
                        'WhatsApp',
                        'Bienvenida y automatizaciones',
                        Icons.chat_outlined,
                      ),
                      (
                        'Notificaciones',
                        'Alertas y tiempos de respuesta',
                        Icons.notifications_outlined,
                      ),
                    ])
                      ListTile(
                        selected:
                            _settingsTab ==
                            const [
                              ('General', 'Cuenta y empresa', Icons.tune),
                              (
                                'Regional',
                                'Idioma y zona horaria',
                                Icons.public,
                              ),
                              (
                                'Integraciones',
                                'Conexiones externas',
                                Icons.hub_outlined,
                              ),
                              (
                                'WhatsApp',
                                'Bienvenida y automatizaciones',
                                Icons.chat_outlined,
                              ),
                              (
                                'Notificaciones',
                                'Alertas y tiempos de respuesta',
                                Icons.notifications_outlined,
                              ),
                            ].indexOf(item),
                        leading: Tooltip(message: item.$1, child: Icon(item.$3)),
                        title: MediaQuery.sizeOf(context).width < 1000 ? null : Text(item.$1),
                        subtitle: MediaQuery.sizeOf(context).width < 1000 ? null : Text(item.$2),
                        onTap: () => setState(
                          () => _settingsTab = const [
                            ('General', 'Cuenta y empresa', Icons.tune),
                            ('Regional', 'Idioma y zona horaria', Icons.public),
                            (
                              'Integraciones',
                              'Conexiones externas',
                              Icons.hub_outlined,
                            ),
                            (
                              'WhatsApp',
                              'Bienvenida y automatizaciones',
                              Icons.chat_outlined,
                            ),
                            (
                              'Notificaciones',
                              'Alertas y tiempos de respuesta',
                              Icons.notifications_outlined,
                            ),
                          ].indexOf(item),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    if (_settingsTab == 0)
                      const TabBar(
                        tabs: [
                          Tab(text: 'Información personal'),
                          Tab(text: 'Información de la empresa'),
                        ],
                      ),
                    Expanded(
                      child: _settingsTab == 0
                          ? TabBarView(
                              children: [
                                _PersonalSettings(
                                  nameController: _nameController,
                                  avatarUrl: _avatarUrl,
                                  saving: _saving,
                                  uploading: _uploading,
                                  message: _message,
                                  onSave: _saveProfile,
                                  onPickAvatar: _pickAvatar,
                                ),
                                _CompanySettings(
                                  tenant: widget.tenant,
                                  sector: _sector,
                                  saving: _saving,
                                  uploadingLogo: _uploadingLogo,
                                  message: _message,
                                  onSectorChanged: (value) =>
                                      setState(() => _sector = value),
                                  onSave: () {
                                    _save();
                                    setState(() => _editingCompany = false);
                                  },
                                  onPickLogo: _pickLogo,
                                  editing: _editingCompany,
                                  onEdit: () =>
                                      setState(() => _editingCompany = true),
                                  onCancel: () =>
                                      setState(() => _editingCompany = false),
                                ),
                              ],
                            )
                          : _settingsTab == 1
                          ? _RegionalSettings(
                              language: _language,
                              timezone: _timezone,
                              saving: _saving,
                              message: _message,
                              onLanguageChanged: (value) =>
                                  setState(() => _language = value),
                              onTimezoneChanged: (value) =>
                                  setState(() => _timezone = value),
                              onSave: _saveRegional,
                            )
                          : _settingsTab == 2
                          ? ExternalApiPanel(
                              tenantId: widget.tenant['id'] as String,
                            )
                          : _settingsTab == 3
                          ? _WhatsAppSettings(
                              tenantId: widget.tenant['id'] as String,
                              canManage: widget.role == 'tenant_admin',
                            )
                          : _TenantNotificationSettings(
                              tenantId: widget.tenant['id'] as String,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RegionalSettings extends StatelessWidget {
  const _RegionalSettings({
    required this.language,
    required this.timezone,
    required this.saving,
    required this.message,
    required this.onLanguageChanged,
    required this.onTimezoneChanged,
    required this.onSave,
  });

  final String language;
  final String timezone;
  final bool saving;
  final String? message;
  final ValueChanged<String> onLanguageChanged;
  final ValueChanged<String> onTimezoneChanged;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Preferencias regionales',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text('Configura el idioma y la zona horaria de tu empresa.'),
        const SizedBox(height: 24),
        DropdownButtonFormField<String>(
          initialValue: language,
          decoration: const InputDecoration(
            labelText: 'Idioma',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'es', child: Text('Español')),
            DropdownMenuItem(value: 'en', child: Text('English')),
          ],
          onChanged: saving
              ? null
              : (value) {
                  if (value != null) onLanguageChanged(value);
                },
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: timezone,
          decoration: const InputDecoration(
            labelText: 'Zona horaria',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(
              value: 'America/Bogota',
              child: Text('Bogotá (GMT-5)'),
            ),
            DropdownMenuItem(
              value: 'America/Mexico_City',
              child: Text('Ciudad de México (GMT-6)'),
            ),
            DropdownMenuItem(
              value: 'America/New_York',
              child: Text('Nueva York (GMT-5/-4)'),
            ),
            DropdownMenuItem(
              value: 'Europe/Madrid',
              child: Text('Madrid (GMT+1/+2)'),
            ),
          ],
          onChanged: saving
              ? null
              : (value) {
                  if (value != null) onTimezoneChanged(value);
                },
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: saving ? null : onSave,
          icon: const Icon(Icons.save_outlined),
          label: Text(saving ? 'Guardando...' : 'Guardar preferencias'),
        ),
        if (message != null) ...[const SizedBox(height: 12), Text(message!)],
      ],
    );
  }
}

class _TenantNotificationSettings extends StatefulWidget {
  const _TenantNotificationSettings({required this.tenantId});

  final String tenantId;

  @override
  State<_TenantNotificationSettings> createState() =>
      _TenantNotificationSettingsState();
}

class _TenantNotificationSettingsState
    extends State<_TenantNotificationSettings> {
  bool _browserEnabled = true;
  bool _emailEnabled = true;
  double _thresholdMinutes = 15;
  bool _loading = true;
  bool _saving = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final row = await Supabase.instance.client
          .from('tenant_notification_settings')
          .select()
          .eq('tenant_id', widget.tenantId)
          .eq('user_id', userId)
          .maybeSingle();
      if (!mounted) return;
      if (row != null) {
        setState(() {
          _browserEnabled = row['browser_notifications_enabled'] as bool? ?? true;
          _emailEnabled = row['email_notifications_enabled'] as bool? ?? true;
          _thresholdMinutes =
              (row['unanswered_chat_threshold_minutes'] as num?)?.toDouble() ??
              15;
        });
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await Supabase.instance.client
          .from('tenant_notification_settings')
          .upsert({
            'tenant_id': widget.tenantId,
            'user_id': userId,
            'browser_notifications_enabled': _browserEnabled,
            'email_notifications_enabled': _emailEnabled,
            'unanswered_chat_threshold_minutes': _thresholdMinutes.round(),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          });
      if (mounted) setState(() => _message = 'Preferencias de notificación guardadas.');
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Notificaciones y alertas',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Configura qué alertas recibe cada usuario y cuándo avisar sobre chats sin respuesta.',
        ),
        const SizedBox(height: 20),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Notificaciones del navegador'),
          subtitle: const Text('Muestra alertas aunque ITONE esté en otra pestaña.'),
          value: _browserEnabled,
          onChanged: (value) => setState(() => _browserEnabled = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Notificaciones por correo'),
          subtitle: const Text('Preparado para alertas operativas por correo.'),
          value: _emailEnabled,
          onChanged: (value) => setState(() => _emailEnabled = value),
        ),
        const SizedBox(height: 16),
        Text(
          'Avisar si un chat permanece sin respuesta: '
          '${_thresholdMinutes.round()} minutos',
        ),
        Slider(
          value: _thresholdMinutes,
          min: 5,
          max: 120,
          divisions: 23,
          label: '${_thresholdMinutes.round()} min',
          onChanged: (value) => setState(() => _thresholdMinutes = value),
        ),
        const SizedBox(height: 12),
        if (_message != null)
          Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(_saving ? 'Guardando...' : 'Guardar preferencias'),
          ),
        ),
      ],
    );
  }
}

class _WhatsAppSettings extends StatelessWidget {
  const _WhatsAppSettings({required this.tenantId, required this.canManage});

  final String tenantId;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: const TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: 'Integración'),
                Tab(text: 'Plantillas'),
                Tab(text: 'Respuestas automáticas'),
                Tab(text: 'SLA'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _WhatsAppIntegrationPanel(key: ValueKey(tenantId), tenantId: tenantId, canManage: canManage),
                WhatsAppTemplatesPanel(key: ValueKey('templates-$tenantId'), tenantId: tenantId),
                BotSettingsPanel(key: ValueKey('bots-$tenantId'), tenantId: tenantId),
                _WhatsAppSlaSettings(tenantId: tenantId),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WhatsAppIntegrationPanel extends StatefulWidget {
  const _WhatsAppIntegrationPanel({super.key, required this.tenantId, required this.canManage});

  final String tenantId;
  final bool canManage;

  @override
  State<_WhatsAppIntegrationPanel> createState() =>
      _WhatsAppIntegrationPanelState();
}

class _WhatsAppIntegrationPanelState extends State<_WhatsAppIntegrationPanel> {
  final _businessIdController = TextEditingController();
  final _phoneIdController = TextEditingController();
  final _phoneController = TextEditingController();
  final _nameController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _sdkReady = false;
  String? _configId;
  String? _setupError;
  String _onboardingMode = 'cloud_api';
  String _historyStatus = 'not_requested';
  int _historyProgress = 0;
  String? _historyError;
  String _status = 'not_configured';
  String? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _businessIdController.dispose();
    _phoneIdController.dispose();
    _phoneController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _sdkReady = false;
      _setupError = null;
      _message = null;
      _status = 'not_configured';
      _onboardingMode = 'cloud_api';
      _businessIdController.clear();
      _phoneIdController.clear();
      _phoneController.clear();
      _nameController.clear();
      _historyStatus = 'not_requested';
      _historyProgress = 0;
      _historyError = null;
    });
    try {
      final row = await Supabase.instance.client
          .from('tenant_integrations')
          .select('status, metadata')
          .eq('tenant_id', widget.tenantId)
          .eq('provider', 'whatsapp')
          .maybeSingle();
      if (row != null) {
        final metadata = Map<String, dynamic>.from(
          (row['metadata'] as Map?) ?? const {},
        );
        _status = row['status'] as String? ?? 'not_configured';
        _businessIdController.text =
            metadata['business_account_id'] as String? ?? '';
        _phoneIdController.text = metadata['phone_number_id'] as String? ?? '';
        _phoneController.text =
            metadata['display_phone_number'] as String? ?? '';
        _nameController.text = metadata['name'] as String? ?? '';
        _onboardingMode = metadata['onboarding_mode'] as String? ?? 'cloud_api';
        final account = await Supabase.instance.client
            .from('whatsapp_accounts')
            .select('history_sync_status, history_sync_progress, history_sync_error')
            .eq('tenant_id', widget.tenantId)
            .eq('phone_number_id', _phoneIdController.text)
            .maybeSingle();
        if (account != null) {
          _historyStatus = account['history_sync_status'] as String;
          _historyProgress = account['history_sync_progress'] as int;
          _historyError = account['history_sync_error'] as String?;
        }
      }
    } on PostgrestException {
      _message = 'No se pudo consultar la conexión. Actualiza el estado o contacta con soporte.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (!WhatsAppSignup.supported || !mounted) return;
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'connect-whatsapp-coexistence',
        body: {'tenant_id': widget.tenantId, 'action': 'configuration'},
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      await WhatsAppSignup.prepare(
        data['app_id'] as String,
        data['graph_version'] as String,
      );
      if (mounted) {
        setState(() {
          _configId = data['config_id'] as String;
          _sdkReady = true;
          _setupError = null;
        });
      }
    } on FunctionException {
      if (mounted) {
        setState(() => _setupError =
            'No se pudo preparar la conexión. Actualiza el estado o contacta con soporte.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _setupError =
            'No se pudo abrir la conexión con Meta. Revisa el navegador y vuelve a intentarlo.');
      }
    }
  }

  Future<void> _connectCoexistence() async {
    if (_saving || !_sdkReady || _configId == null) return;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final signup = jsonDecode(await WhatsAppSignup.connect(_configId!));
      if (!mounted) return;
      final response = await Supabase.instance.client.functions.invoke(
        'connect-whatsapp-coexistence',
        body: {
          'tenant_id': widget.tenantId,
          ...Map<String, dynamic>.from(signup as Map),
        },
      );
      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['ok'] != true) {
        throw StateError(data['error']?.toString() ?? 'Meta no confirmó la conexión.');
      }
      await _load();
      if (mounted) {
        setState(() => _message = data['message'] as String);
      }
    } on FunctionException catch (error) {
      if (mounted) {
        final details = error.details;
        setState(() => _message =
            details is Map ? details['error']?.toString() : error.reasonPhrase);
      }
    } catch (error) {
      if (mounted) setState(() => _message = 'No se completó la conexión: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final hasIntegration =
        _businessIdController.text.isNotEmpty ||
        _phoneIdController.text.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        WhatsAppConnectionHeader(
          configured: hasIntegration,
          onboardingMode: _onboardingMode,
          statusLabel: _integrationStatusLabel(_status),
        ),
        const SizedBox(height: 24),
        if (hasIntegration && _onboardingMode == 'coexistence')
          Card(
            child: ListTile(
              leading: const Icon(Icons.phone_android),
              title: Text(_phoneController.text.isEmpty
                  ? 'WhatsApp de tu empresa'
                  : _phoneController.text),
              subtitle: Text(_nameController.text.isEmpty
                  ? 'Cuenta autorizada por tu empresa'
                  : _nameController.text),
            ),
          ),
        const SizedBox(height: 12),
        if (hasIntegration && _onboardingMode != 'coexistence')
          const Text(
            'Hay una conexión anterior pendiente de actualizar. Pulsa Conectar '
            'WhatsApp Business para autorizar el número de tu empresa. Si no puedes '
            'completar el proceso, contacta con soporte. No elimines el número.',
          ),
        const SizedBox(height: 12),
        const Text(
          'En Meta selecciona conectar tu WhatsApp Business existente y '
          'autoriza compartir el historial si deseas importarlo (hasta 180 días). '
          'No se importan grupos; los adjuntos históricos tienen límites de Meta.',
        ),
        if (!WhatsAppSignup.supported) ...[
          const SizedBox(height: 12),
          const Text('Realiza la conexión inicial desde ITONE en un navegador web.'),
        ],
        if (_setupError != null) ...[
          const SizedBox(height: 12),
          Text(_setupError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: _saving || !_sdkReady ? null : _connectCoexistence,
              icon: const Icon(Icons.phone_android),
              label: Text(_saving ? 'Conectando...' : 'Conectar WhatsApp Business'),
            ),
            OutlinedButton.icon(
              onPressed: _saving || _loading ? null : _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Actualizar estado'),
            ),
          ],
        ),
        if (_onboardingMode == 'coexistence') ...[
          const SizedBox(height: 14),
          Text('Historial: ${_historyStatusLabel(_historyStatus)} ($_historyProgress%)'),
          if (_historyStatus == 'pending' || _historyStatus == 'syncing')
            LinearProgressIndicator(value: _historyProgress / 100),
          if (_historyError != null)
            const Text('No se pudo completar la importación. Contacta con soporte.'),
          const Text(
            'Actualizar estado consulta el progreso; no repite la solicitud '
            'de importación. Coexistencia no elimina restricciones de Meta ni '
            'la ventana de 24 horas para mensajes libres enviados por API.',
          ),
        ],
        if (_message != null) ...[const SizedBox(height: 14), Text(_message!)],
        if (widget.canManage) ...[
          const SizedBox(height: 20),
          WhatsAppCloudNumberForm(tenantId: widget.tenantId),
        ],
      ],
    );
  }
}

String _historyStatusLabel(String status) => switch (status) {
  'not_requested' => 'No solicitado',
  'pending' => 'Solicitud enviada a Meta',
  'syncing' => 'Importando',
  'complete' => 'Importación completada',
  'declined' => 'Historial no autorizado',
  'error' => 'Error de sincronización',
  _ => status,
};

String _integrationStatusLabel(String status) {
  switch (status) {
    case 'active':
      return 'Activa';
    case 'configuring':
      return 'Pendiente de validación';
    case 'error':
      return 'Con error';
    case 'restricted':
      return 'Con restricciones';
    case 'disabled':
      return 'Deshabilitada';
    default:
      return 'No configurada';
  }
}

class _WhatsAppSlaSettings extends StatefulWidget {
  const _WhatsAppSlaSettings({required this.tenantId});

  final String tenantId;

  @override
  State<_WhatsAppSlaSettings> createState() => _WhatsAppSlaSettingsState();
}

class _WhatsAppSlaSettingsState extends State<_WhatsAppSlaSettings> {
  final _firstResponseController = TextEditingController();
  final _resolutionController = TextEditingController();
  final _escalationController = TextEditingController();
  bool _enabled = false;
  bool _businessHoursOnly = true;
  String _startTime = '08:00';
  String _endTime = '17:00';
  String _timezone = 'America/Bogota';
  bool _loading = true;
  bool _saving = false;
  bool _editing = false;
  String? _feedback;

  @override
  void initState() {
    super.initState();
    _firstResponseController.text = '15';
    _resolutionController.text = '240';
    _escalationController.text = '10';
    _load();
  }

  @override
  void dispose() {
    _firstResponseController.dispose();
    _resolutionController.dispose();
    _escalationController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final row = await Supabase.instance.client
          .from('tenant_integrations')
          .select('metadata')
          .eq('tenant_id', widget.tenantId)
          .eq('provider', 'whatsapp_sla')
          .maybeSingle();
      final metadata = Map<String, dynamic>.from(
        (row?['metadata'] as Map?) ?? const {},
      );
      _enabled = metadata['enabled'] as bool? ?? false;
      _businessHoursOnly = metadata['business_hours_only'] as bool? ?? true;
      _startTime = metadata['start_time'] as String? ?? '08:00';
      _endTime = metadata['end_time'] as String? ?? '17:00';
      _timezone = metadata['timezone'] as String? ?? 'America/Bogota';
      _firstResponseController.text =
          '${metadata['first_response_minutes'] ?? 15}';
      _resolutionController.text = '${metadata['resolution_minutes'] ?? 240}';
      _escalationController.text = '${metadata['escalation_minutes'] ?? 10}';
    } on PostgrestException catch (error) {
      _feedback = error.message;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int? _minutes(TextEditingController controller) =>
      int.tryParse(controller.text.trim());

  Future<void> _save() async {
    final firstResponse = _minutes(_firstResponseController);
    final resolution = _minutes(_resolutionController);
    final escalation = _minutes(_escalationController);
    if (firstResponse == null || firstResponse < 1) {
      setState(() => _feedback = 'La primera respuesta debe ser mayor que cero.');
      return;
    }
    if (resolution == null || resolution < firstResponse) {
      setState(() => _feedback =
          'La resolución debe ser mayor o igual al tiempo de primera respuesta.');
      return;
    }
    if (escalation == null || escalation < 1) {
      setState(() => _feedback = 'El escalamiento debe ser mayor que cero.');
      return;
    }
    setState(() {
      _saving = true;
      _feedback = null;
    });
    try {
      await Supabase.instance.client.from('tenant_integrations').upsert({
        'tenant_id': widget.tenantId,
        'provider': 'whatsapp_sla',
        'status': _enabled ? 'active' : 'disabled',
        'metadata': {
          'enabled': _enabled,
          'business_hours_only': _businessHoursOnly,
          'start_time': _startTime,
          'end_time': _endTime,
          'timezone': _timezone,
          'first_response_minutes': firstResponse,
          'resolution_minutes': resolution,
          'escalation_minutes': escalation,
        },
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'tenant_id,provider');
      if (mounted) {
        setState(() {
          _editing = false;
          _feedback = 'Configuración SLA guardada.';
        });
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _feedback = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _timeLabel(String value) {
    final parts = value.split(':');
    final hour = int.tryParse(parts.first) ?? 0;
    final minute = parts.length > 1 ? parts[1] : '00';
    final suffix = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;
    return '$displayHour:$minute $suffix';
  }

  Future<void> _pickTime({required bool start}) async {
    final current = (start ? _startTime : _endTime).split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(current.first) ?? 8,
      minute: int.tryParse(current[1]) ?? 0,
    );
    final selected = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (selected == null) return;
    final value =
        '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (start) {
        _startTime = value;
      } else {
        _endTime = value;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final readOnly = !_editing;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Icon(Icons.timer_outlined, color: theme.colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Acuerdos de nivel de servicio',
                style: theme.textTheme.titleLarge,
              ),
            ),
            OutlinedButton.icon(
              onPressed: _saving ? null : () => setState(() => _editing = true),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Define los tiempos de atención y las condiciones para escalar conversaciones.',
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _enabled,
                  onChanged: readOnly
                      ? null
                      : (value) => setState(() => _enabled = value),
                  title: const Text('Activar SLA para WhatsApp'),
                  subtitle: Text(_enabled ? 'Activo' : 'Desactivado'),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _businessHoursOnly,
                  onChanged: readOnly
                      ? null
                      : (value) =>
                          setState(() => _businessHoursOnly = value),
                  title: const Text('Contar únicamente dentro del horario laboral'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: _timezone,
                  decoration: const InputDecoration(
                    labelText: 'Zona horaria',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'America/Bogota',
                      child: Text('America/Bogota (UTC-05:00)'),
                    ),
                    DropdownMenuItem(
                      value: 'America/Mexico_City',
                      child: Text('America/Mexico_City (UTC-06:00)'),
                    ),
                    DropdownMenuItem(
                      value: 'America/New_York',
                      child: Text('America/New_York'),
                    ),
                    DropdownMenuItem(
                      value: 'UTC',
                      child: Text('UTC'),
                    ),
                  ],
                  onChanged: readOnly
                      ? null
                      : (value) {
                          if (value != null) setState(() => _timezone = value);
                        },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _SlaTimeField(
                        label: 'Inicio de atención',
                        value: _timeLabel(_startTime),
                        enabled: !readOnly,
                        onTap: () => _pickTime(start: true),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SlaTimeField(
                        label: 'Fin de atención',
                        value: _timeLabel(_endTime),
                        enabled: !readOnly,
                        onTap: () => _pickTime(start: false),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Text(
                  'Tiempos objetivo (minutos)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                _SlaNumberField(
                  controller: _firstResponseController,
                  label: 'Primera respuesta',
                  readOnly: readOnly,
                ),
                const SizedBox(height: 12),
                _SlaNumberField(
                  controller: _resolutionController,
                  label: 'Resolución máxima',
                  readOnly: readOnly,
                ),
                const SizedBox(height: 12),
                _SlaNumberField(
                  controller: _escalationController,
                  label: 'Escalar al supervisor después de',
                  readOnly: readOnly,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving || readOnly ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Guardando...' : 'Guardar configuración SLA'),
        ),
        if (!readOnly)
          TextButton(
            onPressed: _saving ? null : () => setState(() => _editing = false),
            child: const Text('Cancelar'),
          ),
        if (_feedback != null) ...[
          const SizedBox(height: 10),
          Text(_feedback!),
        ],
      ],
    );
  }
}

class _SlaTimeField extends StatelessWidget {
  const _SlaTimeField({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: const Icon(Icons.schedule),
        ),
        child: Text(value),
      ),
    );
  }
}

class _SlaNumberField extends StatelessWidget {
  const _SlaNumberField({
    required this.controller,
    required this.label,
    required this.readOnly,
  });

  final TextEditingController controller;
  final String label;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      readOnly: readOnly,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        suffixText: 'min',
        border: const OutlineInputBorder(),
      ),
    );
  }
}

class _PersonalSettings extends StatelessWidget {
  const _PersonalSettings({
    required this.nameController,
    required this.avatarUrl,
    required this.saving,
    required this.uploading,
    required this.message,
    required this.onSave,
    required this.onPickAvatar,
  });

  final TextEditingController nameController;
  final String? avatarUrl;
  final bool saving;
  final bool uploading;
  final String? message;
  final VoidCallback onSave;
  final VoidCallback onPickAvatar;

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Información personal',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text('Administra la información visible de tu usuario.'),
        const SizedBox(height: 24),
        Center(
          child: Column(
            children: [
              CircleAvatar(
                radius: 42,
                backgroundImage: avatarUrl == null
                    ? null
                    : NetworkImage(avatarUrl!),
                child: avatarUrl != null
                    ? null
                    : Text(
                        (nameController.text.isEmpty
                                ? user?.email ?? 'U'
                                : nameController.text)
                            .substring(0, 1)
                            .toUpperCase(),
                        style: const TextStyle(fontSize: 28),
                      ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: uploading ? null : onPickAvatar,
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(uploading ? 'Subiendo...' : 'Subir foto'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: nameController,
          decoration: const InputDecoration(
            labelText: 'Nombre de la persona',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          initialValue: user?.email ?? '',
          readOnly: true,
          decoration: const InputDecoration(
            labelText: 'Correo electrónico',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: saving ? null : onSave,
          icon: const Icon(Icons.save_outlined),
          label: Text(saving ? 'Guardando...' : 'Guardar información personal'),
        ),
        if (message != null) ...[const SizedBox(height: 12), Text(message!)],
      ],
    );
  }
}

class _CompanySettings extends StatelessWidget {
  const _CompanySettings({
    required this.tenant,
    required this.sector,
    required this.saving,
    required this.uploadingLogo,
    required this.message,
    required this.onSectorChanged,
    required this.onSave,
    required this.onPickLogo,
    required this.editing,
    required this.onEdit,
    required this.onCancel,
  });

  final Map<String, dynamic> tenant;
  final String sector;
  final bool saving;
  final bool uploadingLogo;
  final String? message;
  final ValueChanged<String> onSectorChanged;
  final VoidCallback onSave;
  final VoidCallback onPickLogo;
  final bool editing;
  final VoidCallback onEdit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Información de la empresa',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Estos datos definirán la experiencia operativa del tenant.',
        ),
        const SizedBox(height: 24),
        if (!editing)
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Editar'),
            ),
          ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: (tenant['logo_url'] as String?) == null
                    ? Icon(
                        Icons.business_outlined,
                        size: 34,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.network(
                          tenant['logo_url'] as String,
                          fit: BoxFit.contain,
                          width: 76,
                          height: 76,
                        ),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Logo de la empresa',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    const Text('Se mostrará en la barra superior de ITONE.'),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: !editing || uploadingLogo ? null : onPickLogo,
                      icon: const Icon(Icons.upload_outlined),
                      label: Text(uploadingLogo ? 'Subiendo...' : 'Subir logo'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        TextFormField(
          initialValue: tenant['name'] as String? ?? '',
          readOnly: true,
          decoration: const InputDecoration(
            labelText: 'Nombre de la empresa',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: sector,
          decoration: const InputDecoration(
            labelText: 'Sector de la empresa',
            border: OutlineInputBorder(),
          ),
          items: _tenantSectors.entries
              .map(
                (entry) => DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value),
                ),
              )
              .toList(),
          onChanged: !editing || saving
              ? null
              : (value) {
                  if (value != null) onSectorChanged(value);
                },
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: !editing || saving ? null : onSave,
          icon: const Icon(Icons.save_outlined),
          label: Text(saving ? 'Guardando...' : 'Guardar sector'),
        ),
        if (message != null) ...[const SizedBox(height: 12), Text(message!)],
        if (editing)
          TextButton(
            onPressed: saving ? null : onCancel,
            child: const Text('Cancelar'),
          ),
      ],
    );
  }
}

class _WhatsAppBusinessInbox extends StatefulWidget {
  const _WhatsAppBusinessInbox({
    super.key,
    required this.tenantId,
    this.initialAccountId,
    this.initialConversationId,
  });

  final String tenantId;
  final String? initialAccountId;
  final String? initialConversationId;

  @override
  State<_WhatsAppBusinessInbox> createState() => _WhatsAppBusinessInboxState();
}

class _WhatsAppBusinessInboxState extends State<_WhatsAppBusinessInbox> {
  final _messageController = TextEditingController();
  final _messagesScrollController = ScrollController();
  List<Map<String, dynamic>> _conversations = [];
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _accounts = [];
  late String? _selectedAccountId = widget.initialAccountId;
  late String? _selectedConversationId = widget.initialConversationId;
  late bool _openingRequestedConversation = widget.initialConversationId != null;
  bool _loading = true;
  bool _loadingMessages = false;
  bool _mobileChatOpen = false;
  bool _sending = false;
  bool _profileOpen = false;
  bool _connected = false;
  String _search = '';
  String _filter = 'Todas';
  int _accountsRequest = 0;
  int _conversationsRequest = 0;
  int _messagesRequest = 0;
  String? _error;
  RealtimeChannel? _realtimeChannel;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    await _loadAccounts();
    if (mounted) _subscribeToWhatsAppChanges();
  }

  Future<void> _loadAccounts() async {
    final request = ++_accountsRequest;
    try {
      final rows = await _client.from('whatsapp_accounts')
          .select('id,name,display_phone_number,status')
          .eq('tenant_id', widget.tenantId)
          .order('created_at');
      if (!mounted || request != _accountsRequest) return;
      final accounts = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      if (_openingRequestedConversation &&
          !accounts.any((account) => account['id'] == _selectedAccountId)) {
        throw const PostgrestException(message: 'Ya no tienes acceso al número de la validación solicitada.');
      }
      setState(() {
        _accounts = accounts;
        if (!accounts.any((a) => a['id'] == _selectedAccountId)) {
          _selectedAccountId = accounts.isEmpty ? null : accounts.first['id'] as String;
          _selectedConversationId = null;
          _messages = [];
          _conversations = [];
          _mobileChatOpen = false;
          _profileOpen = false;
          _search = '';
          _filter = 'Todas';
        }
      });
      await _loadConversations();
    } on PostgrestException catch (error) {
      if (request == _accountsRequest) _accountLoadFailed(error.message);
    } catch (_) {
      if (request == _accountsRequest) _accountLoadFailed('No se pudieron cargar los números de WhatsApp.');
    }
  }

  void _accountLoadFailed(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
      _accounts = [];
      _selectedAccountId = null;
      _conversations = [];
      _selectedConversationId = null;
      _messages = [];
      _profileOpen = false;
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _messagesScrollController.dispose();
    final channel = _realtimeChannel;
    if (channel != null) {
      _client.removeChannel(channel);
    }
    super.dispose();
  }

  void _subscribeToWhatsAppChanges() {
    _realtimeChannel = _client
        .channel('whatsapp-inbox-${widget.tenantId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'whatsapp_bot_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'tenant_id',
            value: widget.tenantId,
          ),
          callback: (_) => _loadConversations(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'whatsapp_conversations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'tenant_id',
            value: widget.tenantId,
          ),
          callback: (_) => _loadConversations(refreshMessages: false),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'whatsapp_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'tenant_id',
            value: widget.tenantId,
          ),
          callback: (event) {
            if (!mounted) return;
            final deleted = event.eventType == PostgresChangeEvent.delete;
            final record = deleted ? event.oldRecord : event.newRecord;
            if (record['conversation_id'] == _selectedConversationId ||
                (deleted && _messages.any((message) => message['id'] == record['id']))) {
              final wasNearBottom = !_messagesScrollController.hasClients ||
                  _messagesScrollController.position.extentAfter < 100;
              setState(() => _messages = mergeWhatsAppMessage(_messages, record, deleted: deleted));
              if (!deleted && wasNearBottom) _scrollMessagesToBottom();
            }
          },
        )
        .subscribe((status, error) {
          if (!mounted) return;
          if (status == RealtimeSubscribeStatus.subscribed) {
            setState(() => _connected = true);
            _loadConversations();
          } else if (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut) {
            setState(() {
              _connected = false;
              _error = 'La conexión en tiempo real se interrumpió. Actualiza el chat mientras se reconecta.';
            });
          }
        });
  }

  Future<void> _loadConversations({
    bool preserveSelection = true,
    bool refreshMessages = true,
  }) async {
    final request = ++_conversationsRequest;
    final accountId = _selectedAccountId;
    if (accountId == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _conversations = [];
          _selectedConversationId = null;
          _messages = [];
        });
      }
      return;
    }
    final previousSelection = _selectedConversationId;
    try {
      final rows = await _client.rpc('list_whatsapp_patient_conversations', params: {
        'p_tenant_id': widget.tenantId,
        'p_account_id': accountId,
      });
      final conversations = (rows as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      if (!mounted || accountId != _selectedAccountId || request != _conversationsRequest) return;
      if (_openingRequestedConversation &&
          !conversations.any((row) => row['id'] == _selectedConversationId)) {
        throw const PostgrestException(message: 'La conversación de la validación ya no está disponible.');
      }
      setState(() {
        _conversations = conversations;
        _loading = false;
        _error = null;
        if (_openingRequestedConversation) {
          _openingRequestedConversation = false;
          _mobileChatOpen = true;
        }
        if (!preserveSelection ||
            _selectedConversationId == null ||
            !conversations.any((row) => row['id'] == _selectedConversationId)) {
          _selectedConversationId = conversations.isEmpty
              ? null
              : conversations.first['id'] as String;
          _messages = [];
          _profileOpen = false;
        }
      });
      if (_selectedConversationId != null &&
          (refreshMessages || previousSelection != _selectedConversationId)) {
        await _loadMessages(
          showLoading: refreshMessages && _messages.isEmpty,
        );
      }
    } on PostgrestException catch (error) {
      if (mounted && accountId == _selectedAccountId && request == _conversationsRequest) {
        setState(() {
          _loading = false;
          _error = error.message;
          _conversations = [];
          _selectedConversationId = null;
          _messages = [];
          _profileOpen = false;
        });
      }
    }
  }

  Future<void> _loadMessages({bool showLoading = true}) async {
    final request = ++_messagesRequest;
    final conversationId = _selectedConversationId;
    if (conversationId == null) {
      if (mounted) setState(() => _messages = []);
      return;
    }
    if (showLoading) setState(() => _loadingMessages = true);
    try {
      final rows = await _client
          .from('whatsapp_messages')
          .select(
            'id, direction, message_type, body, created_at, provider_timestamp, delivery_status, delivery_error, source, media_id, original_message_id',
          )
          .eq('tenant_id', widget.tenantId)
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: true);
      if (!mounted || conversationId != _selectedConversationId || request != _messagesRequest) return;
      setState(() {
        _messages = (rows as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        _messages.sort((a, b) {
          final aDate = DateTime.tryParse((a['provider_timestamp'] ?? a['created_at']) as String? ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0);
          final bDate = DateTime.tryParse((b['provider_timestamp'] ?? b['created_at']) as String? ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0);
          return aDate.compareTo(bDate);
        });
        _loadingMessages = false;
      });
      _scrollMessagesToBottom();
    } on PostgrestException catch (error) {
      if (mounted && conversationId == _selectedConversationId && request == _messagesRequest) {
        setState(() { _loadingMessages = false; _error = error.message; _messages = []; });
      }
    }

  }

  void _scrollMessagesToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_messagesScrollController.hasClients) return;
      _messagesScrollController.animateTo(
        _messagesScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendMessage() async {
    final conversationId = _selectedConversationId;
    final message = _messageController.text.trim();
    if (conversationId == null || message.isEmpty || _sending) return;
    setState(() { _sending = true; _error = null; });
    try {
      await _client.functions.invoke(
        'send-whatsapp-message',
        body: {
          'tenant_id': widget.tenantId,
          'conversation_id': conversationId,
          'message': message,
        },
      );
      if (!mounted) return;
      if (_selectedConversationId == conversationId &&
          _messageController.text.trim() == message) {
        _messageController.clear();
      }
      await Future.wait([
        _loadConversations(refreshMessages: false),
        _loadMessages(showLoading: false),
      ]);
      _scrollMessagesToBottom();
    } on FunctionException catch (error) {
      if (mounted) setState(() => _error = error.details?.toString() ?? error.reasonPhrase);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Map<String, dynamic>? get _selectedConversation {
    for (final conversation in _conversations) {
      if (conversation['id'] == _selectedConversationId) return conversation;
    }
    return null;
  }

  Map<String, dynamic> _contact(Map<String, dynamic> conversation) {
    final value = conversation['whatsapp_contacts'];
    return value is List
        ? (value.isEmpty ? <String, dynamic>{} : Map<String, dynamic>.from(value.first as Map))
        : Map<String, dynamic>.from((value as Map?) ?? const {});
  }

  String _contactName(Map<String, dynamic> contact) =>
      (contact['patient_name'] ?? contact['display_name'] ?? contact['profile_name'] ?? contact['phone_number'] ?? contact['whatsapp_user_id'] ?? 'Contacto') as String;

  String _formatDate(String? value) {
    if (value == null) return '';
    final date = DateTime.tryParse(value)?.toLocal();
    if (date == null) return '';
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  bool _isBot(Map<String, dynamic> conversation) =>
      conversation['bot_enabled'] == true &&
      ['running', 'waiting'].contains(conversation['bot_status']) &&
      conversation['status'] != 'closed';

  bool _matchesFilter(Map<String, dynamic> conversation, String filter) =>
      switch (filter) {
        'Bot' => _isBot(conversation),
        'Humano' => !_isBot(conversation) && conversation['status'] != 'closed',
        'Cerradas' => conversation['status'] == 'closed',
        _ => true,
      };

  List<Map<String, dynamic>> get _visibleConversations =>
      _conversations.where((conversation) {
        final contact = _contact(conversation);
        final query = _search.trim().toLowerCase();
        return _matchesFilter(conversation, _filter) &&
            (query.isEmpty ||
                _contactName(contact).toLowerCase().contains(query) ||
                (contact['phone_number'] as String? ?? '').contains(query));
      }).toList();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final showProfile = constraints.maxWidth >= 1120 && _profileOpen;
        final compact = constraints.maxWidth < 650;
        return Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: double.infinity,
            height: constraints.maxHeight,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                child: Row(children: [
                  Expanded(child: Text('Centro de conversaciones WhatsApp', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
                  const SizedBox(width: 8),
                  Icon(Icons.circle, size: 8, color: _connected ? const Color(0xFF25A65A) : theme.colorScheme.outline),
                  const SizedBox(width: 6),
                  Text(_connected ? 'En vivo' : 'Sin conexión en vivo', style: theme.textTheme.labelSmall),
                ]),
              ),
              const Divider(height: 1),
              Expanded(child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _profileOpen && !showProfile
                ? _contactProfile(theme)
                : compact
                ? (_mobileChatOpen ? _conversationPanel(theme, compact: true) : _conversationList(theme))
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: (constraints.maxWidth * 0.32).clamp(300.0, 390.0), child: _conversationList(theme)),
                      const VerticalDivider(width: 1),
                      Expanded(child: _conversationPanel(theme)),
                      if (showProfile) ...[
                        const VerticalDivider(width: 1),
                        SizedBox(width: 300, child: _contactProfile(theme)),
                      ],
                    ],
                  )),
            ]),
          ),
        );
      },
    );
  }

  Widget _conversationList(ThemeData theme) {
    final visible = _visibleConversations;
    return Column(
      children: [
        Container(
          color: theme.colorScheme.surface,
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
          child: Row(children: [
            Expanded(child: Text('Pacientes', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold))),
            IconButton(tooltip: 'Actualizar', onPressed: _loadAccounts, icon: const Icon(Icons.refresh)),
          ]),
        ),
        if (_accounts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField<String>(
              key: ValueKey(_selectedAccountId),
              initialValue: _selectedAccountId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Número de WhatsApp'),
              items: [
                for (final account in _accounts)
                  DropdownMenuItem(
                    value: account['id'] as String,
                    child: Text(
                      '${account['name'] ?? 'WhatsApp'} · ${account['display_phone_number'] ?? 'Sin número'}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (id) {
                if (id == null || id == _selectedAccountId) return;
                setState(() {
                  _selectedAccountId = id;
                  _selectedConversationId = null;
                  _messages = [];
                  _conversations = [];
                  _loading = true;
                  _mobileChatOpen = false;
                  _profileOpen = false;
                  _messageController.clear();
                  _search = '';
                  _filter = 'Todas';
                });
                _loadConversations(preserveSelection: false);
              },
            ),
          )
        else
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No tienes números asignados. Contacta al administrador.'),
          ),
        if (_error != null)
          Padding(padding: const EdgeInsets.all(12), child: Text(_error!, style: TextStyle(color: theme.colorScheme.error))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: TextField(
            key: ValueKey('patient-search-$_selectedAccountId'),
            onChanged: (value) => setState(() => _search = value),
            decoration: InputDecoration(
              hintText: 'Buscar nombre o teléfono...',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(children: [
            for (final filter in ['Todas', 'Bot', 'Humano', 'Cerradas'])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  showCheckmark: false,
                  label: Text('$filter ${_conversations.where((c) => _matchesFilter(c, filter)).length}'),
                  selected: _filter == filter,
                  onSelected: (_) => setState(() => _filter = filter),
                ),
              ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: visible.isEmpty
              ? const Center(child: Padding(padding: EdgeInsets.all(20), child: Text('No hay conversaciones para mostrar con esta búsqueda o filtro.')))
              : ListView.separated(
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final conversation = visible[index];
                    final contact = _contact(conversation);
                    final name = _contactName(contact);
                    return ListTile(
                      selected: conversation['id'] == _selectedConversationId,
                      selectedTileColor: const Color(0xFFEAF1FF),
                      onTap: () async {
                        setState(() {
                          _selectedConversationId = conversation['id'] as String;
                          _mobileChatOpen = true;
                          _messages = [];
                          _loadingMessages = true;
                          _profileOpen = false;
                          _messageController.clear();
                        });
                        await _loadMessages();
                      },
                      leading: CircleAvatar(backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.14), child: Text(name.substring(0, 1).toUpperCase())),
                      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(conversation['preview'] as String? ?? (conversation['preview_type'] == null ? 'Sin mensajes' : '[Archivo adjunto]'), maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(_formatDate(conversation['last_message_at'] as String?), style: theme.textTheme.labelSmall),
                        const SizedBox(height: 4),
                        Text(conversation['status'] == 'closed' ? 'Cerrada' : _isBot(conversation) ? 'Bot' : 'Humano',
                          style: theme.textTheme.labelSmall?.copyWith(color: _isBot(conversation) ? const Color(0xFF218C4E) : theme.colorScheme.onSurfaceVariant)),
                      ]),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _conversationPanel(ThemeData theme, {bool compact = false}) {
    final conversation = _selectedConversation;
    if (conversation == null) {
      return const Center(child: Text('Selecciona una conversación para comenzar.'));
    }
    final contact = _contact(conversation);
    final name = _contactName(contact);
    return Column(
      children: [
        PatientChatHeader(
          name: name,
          phone: contact['phone_number'] as String? ?? '',
          onBack: compact ? () => setState(() => _mobileChatOpen = false) : null,
          onOpenProfile: () => setState(() => _profileOpen = !_profileOpen),
          onRefresh: _loadMessages,
        ),
        const Divider(height: 1),
        ConversationBotControls(
          key: ValueKey('bot-$_selectedConversationId'),
          tenantId: widget.tenantId,
          conversationId: conversation['id'] as String,
        ),
        if (_error != null)
          Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: TextStyle(color: theme.colorScheme.error))),
        Expanded(
          child: Container(
            width: double.infinity,
            color: const Color(0xFFF1EEE8),
            padding: const EdgeInsets.all(14),
            child: _loadingMessages && _messages.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? const Center(child: Text('No hay mensajes en esta conversación.'))
                    : ListView.builder(
                        controller: _messagesScrollController,
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final message = _messages[index];
                          final sent = message['direction'] == 'outbound';
                          return Align(
                            alignment: sent ? Alignment.centerRight : Alignment.centerLeft,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Column(
                                crossAxisAlignment: sent
                                    ? CrossAxisAlignment.end
                                    : CrossAxisAlignment.start,
                                children: [
                                  if (message['message_type'] != 'image' ||
                                      (message['body'] is String &&
                                          (message['body'] as String).trim().isNotEmpty &&
                                          message['body'] != '[Imagen recibida]'))
                                    _MessageBubble(
                                      text: message['body'] as String? ??
                                          '[Mensaje no compatible]',
                                      sent: sent,
                                      theme: theme,
                                    ),
                                  if (message['media_id'] != null &&
                                      (message['message_type'] == 'image' || message['message_type'] == 'sticker'))
                                    WhatsAppMessageImage(
                                      key: ValueKey('image-${widget.tenantId}-${message['id']}'),
                                      tenantId: widget.tenantId,
                                      messageId: message['id'] as String,
                                    ),
                                  if (message['media_id'] == null && message['message_type'] == 'image')
                                    const Text('Archivo no disponible en ITONE; ábrelo desde WhatsApp Business.'),
                                  WhatsAppMessageStatus(
                                    timestamp: (message['provider_timestamp'] ?? message['created_at']) as String?,
                                    outbound: sent,
                                    status: message['delivery_status'] as String?,
                                  ),
                                  if (message['source'] == 'business_app' || message['source'] == 'history')
                                    Text(
                                      message['source'] == 'history' ? 'Historial importado' : 'Desde el celular',
                                      style: theme.textTheme.labelSmall,
                                    ),
                                  if (sent &&
                                      message['delivery_status'] == 'failed' &&
                                      message['delivery_error'] is String)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        'No entregado: ${message['delivery_error']}',
                                        style: TextStyle(
                                          color: theme.colorScheme.error,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            Expanded(child: TextField(controller: _messageController, enabled: !_sending, onSubmitted: (_) => _sendMessage(), style: const TextStyle(fontSize: 14), decoration: InputDecoration(hintText: 'Escribe un mensaje...', hintStyle: const TextStyle(fontSize: 14), border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11)))),
            const SizedBox(width: 10),
            IconButton.filled(tooltip: 'Enviar mensaje', onPressed: _sending ? null : _sendMessage, icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send)),
          ]),
        ),
      ],
    );
  }

  Widget _contactProfile(ThemeData theme) {
    final conversation = _selectedConversation;
    if (conversation == null) return const SizedBox.shrink();
    final contact = _contact(conversation);
    final name = _contactName(contact);
    return PatientProfilePanel(
      key: ValueKey('patient-${widget.tenantId}-${conversation['id']}'),
      tenantId: widget.tenantId,
      conversationId: conversation['id'] as String,
      contactName: name,
      phone: contact['phone_number'] as String? ?? '',
      messages: _messages,
      onClose: () => setState(() => _profileOpen = false),
      onSaved: () => _loadConversations(refreshMessages: false),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.text,
    required this.sent,
    required this.theme,
  });

  final String text;
  final bool sent;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: sent ? const Color(0xFFDFF7E5) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(color: Color(0x10000000), blurRadius: 6),
        ],
      ),
      child: Text(text),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 270,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(
                icon,
                size: 30,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: Theme.of(context).textTheme.headlineSmall),
                  Text(title),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ErrorPage extends StatelessWidget {
  const ErrorPage({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(message),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
            ],
          ],
        ),
      ),
    );
  }
}

class ConfigurationErrorPage extends StatelessWidget {
  const ConfigurationErrorPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('La configuración de ITONE está incompleta.')),
    );
  }
}
