import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { corsHeaders, json } from "../_shared/whatsapp.ts";
import {
  ExternalApiError,
  executeExternalResource,
  type ExternalResourceInput,
} from "../_shared/external_api.ts";
import {
  agendaCancelRequest,
  agendaCreateBody,
  agendaRangeQuery,
  agendaResourceIds,
  mapAgendaEvents,
  mapAgendaFilters,
  normalizeAgendaConfig,
} from "../_shared/agenda.ts";

const sources = ["none", "api", "outlook", "google"];
const idempotency = /^[A-Za-z0-9._:-]{8,180}$/;

async function requireMember(request: Request, tenantId: string) {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const auth = request.headers.get("Authorization");
  if (!url || !key) throw new ExternalApiError("Configuración incompleta", 500);
  if (!auth) throw new ExternalApiError("Autenticación requerida", 401);
  const client = createClient(url, Deno.env.get("SUPABASE_ANON_KEY") ?? "", {
    global: { headers: { Authorization: auth } },
  });
  const { data: { user }, error } = await client.auth.getUser();
  if (error || !user) throw new ExternalApiError("Autenticación requerida", 401);
  const { data: disabled, error: disabledError } = await client.rpc(
    "is_current_user_disabled",
  );
  if (disabledError) throw disabledError;
  if (disabled) throw new ExternalApiError("Acceso deshabilitado", 403);
  const { data: role, error: roleError } = await client.rpc(
    "current_tenant_role",
    { p_tenant_id: tenantId },
  );
  if (roleError) throw roleError;
  if (!role) throw new ExternalApiError("Sin acceso a esta empresa", 403);
  return {
    admin: createClient(url, key),
    role: role as string,
    userId: user.id,
  };
}

function upstreamError(status: number): never {
  throw new ExternalApiError(
    `La API respondió HTTP ${status}`,
    502,
    "responded",
  );
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return json({ error: "Método no permitido" }, 405);
  }
  let operation = "request";
  try {
    const raw = await request.text();
    if (raw.length > 32 * 1024) {
      throw new ExternalApiError("Solicitud demasiado grande", 413);
    }
    let input: Record<string, unknown>;
    try {
      input = JSON.parse(raw);
    } catch {
      throw new ExternalApiError("JSON inválido");
    }
    if (
      !input || typeof input !== "object" || Array.isArray(input) ||
      typeof input.tenant_id !== "string" || !input.tenant_id
    ) {
      throw new ExternalApiError("tenant_id es obligatorio");
    }
    const tenantId = input.tenant_id;
    operation = "authorize";
    const { admin, role, userId } = await requireMember(request, tenantId);

    if (input.action === "save_settings") {
      operation = "save_settings";
      if (role !== "tenant_admin") {
        throw new ExternalApiError(
          "Solo el administrador puede configurar la agenda",
          403,
        );
      }
      const kind = input.source_kind;
      if (typeof kind !== "string" || !sources.includes(kind)) {
        throw new ExternalApiError("Origen de agenda no soportado");
      }
      const config = normalizeAgendaConfig(input.config);
      const ids = agendaResourceIds(config);
      if (ids.length) {
        const { data, error } = await admin.from("tenant_api_resources")
          .select("id,http_method").eq("tenant_id", tenantId).in("id", ids);
        if (error) throw error;
        const methods = new Map<string, string>(
          (data ?? []).map((row: { id: string; http_method: string }) => [
            row.id,
            row.http_method,
          ]),
        );
        if (ids.some((id) => !methods.has(id))) {
          throw new ExternalApiError("Recurso no encontrado en esta empresa");
        }
        for (
          const id of [config.events.resource_id, config.filters.resource_id]
        ) {
          if (id && methods.get(id) !== "GET") {
            throw new ExternalApiError(
              "Los recursos de citas y filtros deben ser GET",
            );
          }
        }
        for (
          const id of [config.create.resource_id, config.cancel.resource_id]
        ) {
          if (id && methods.get(id) === "GET") {
            throw new ExternalApiError(
              "Crear y cancelar citas requiere recursos POST, PUT, PATCH o DELETE",
            );
          }
        }
      }
      if (kind === "api" && !config.events.resource_id) {
        throw new ExternalApiError("Elige el recurso que lista las citas");
      }
      if (kind === "api" && !config.events.fields.start) {
        throw new ExternalApiError("Elige el campo con la fecha de inicio");
      }
      const { error } = await admin.from("tenant_agenda_settings").upsert({
        tenant_id: tenantId,
        source_kind: kind,
        config,
        updated_by: userId,
        updated_at: new Date().toISOString(),
      });
      if (error) throw error;
      return json({ ok: true, config });
    }

    operation = "read_settings";
    const { data: settings, error: settingsError } = await admin.from(
      "tenant_agenda_settings",
    ).select("source_kind,config").eq("tenant_id", tenantId).maybeSingle();
    if (settingsError) throw settingsError;
    const kind = settings?.source_kind ?? "none";
    if (kind === "outlook" || kind === "google") {
      throw new ExternalApiError(
        `La conexión con ${
          kind === "outlook" ? "Outlook" : "Google Calendar"
        } aún no está habilitada`,
        409,
      );
    }
    if (kind !== "api") {
      throw new ExternalApiError("Elige un origen para la agenda", 409);
    }
    const config = normalizeAgendaConfig(settings?.config);
    const execute = (
      resourceId: string,
      extra: Partial<ExternalResourceInput> = {},
    ) =>
      executeExternalResource(admin, {
        ...extra,
        tenantId,
        resourceId,
        automation: false,
      });

    if (input.action === "list_events") {
      operation = "list_events";
      if (!config.events.resource_id) {
        throw new ExternalApiError("Elige el recurso que lista las citas", 409);
      }
      const result = await execute(config.events.resource_id, {
        query: agendaRangeQuery(config, {
          from: input.from,
          to: input.to,
          filter: input.filter,
          offset: input.offset,
        }),
      });
      if (!result.ok) upstreamError(result.status_code);
      return json({ ok: true, ...mapAgendaEvents(result.body, config) });
    }
    if (input.action === "list_filters") {
      operation = "list_filters";
      if (!config.filters.resource_id) return json({ ok: true, options: [] });
      const result = await execute(config.filters.resource_id);
      if (!result.ok) upstreamError(result.status_code);
      return json({ ok: true, options: mapAgendaFilters(result.body, config) });
    }
    if (input.action === "create_event" || input.action === "cancel_event") {
      operation = input.action;
      const key = input.idempotency_key;
      if (typeof key !== "string" || !idempotency.test(key)) {
        throw new ExternalApiError("Clave de idempotencia inválida");
      }
      const creating = input.action === "create_event";
      const resourceId = creating
        ? config.create.resource_id
        : config.cancel.resource_id;
      if (!resourceId) {
        throw new ExternalApiError(
          creating
            ? "La agenda no tiene configurado cómo crear citas"
            : "La agenda no tiene configurado cómo cancelar citas",
          409,
        );
      }
      const payload = creating
        ? { body: agendaCreateBody(config, input) }
        : agendaCancelRequest(config, input.event_id);
      const result = await execute(resourceId, {
        ...payload,
        idempotencyKey: `agenda:${key}`,
      });
      return json({
        ok: result.ok,
        status_code: result.status_code,
        ...(result.ok
          ? {}
          : {
            error: `La API respondió HTTP ${result.status_code}`,
            outcome: "responded",
          }),
      });
    }
    throw new ExternalApiError("Acción no soportada");
  } catch (error) {
    if (error instanceof ExternalApiError) {
      return json(
        { error: error.message, outcome: error.outcome },
        error.status,
      );
    }
    const code = error !== null && typeof error === "object" &&
        "code" in error && typeof error.code === "string" &&
        /^[0-9A-Z]{5}$/.test(error.code)
      ? error.code
      : undefined;
    console.error("agenda: error interno", { operation, code });
    return json({ error: "No fue posible consultar la agenda" }, 500);
  }
});
