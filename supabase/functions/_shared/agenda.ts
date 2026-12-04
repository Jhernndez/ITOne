import { ExternalApiError } from "./external_api.ts";

type Json = null | boolean | number | string | Json[] | { [key: string]: Json };

export type AgendaSourceKind = "none" | "api" | "outlook" | "google";

export interface AgendaApiConfig {
  events: {
    resource_id: string;
    list_path: string;
    from_param: string;
    to_param: string;
    filter_param: string;
    date_format: "date" | "datetime";
    fields: {
      id: string;
      start: string;
      end: string;
      title: string;
      filter: string;
      status: string;
      detail: string;
    };
  };
  filters: {
    resource_id: string;
    list_path: string;
    value_field: string;
    label_field: string;
    label: string;
  };
  create: {
    resource_id: string;
    fields: {
      start: string;
      end: string;
      title: string;
      filter: string;
      notes: string;
    };
  };
  cancel: {
    resource_id: string;
    id_param: string;
    location: "query" | "body";
  };
}

export interface AgendaEvent {
  id: string;
  start: string;
  end: string | null;
  title: string;
  filter: string;
  status: string;
  detail: string;
}

export interface AgendaFilterOption {
  value: string;
  label: string;
}

export const maxAgendaEvents = 500;
const maxRangeDays = 400;
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const fieldPath = /^[A-Za-z0-9_\-]+(\.[A-Za-z0-9_\-]+)*$/;
const paramName = /^[A-Za-z0-9_.\-\[\]]{1,100}$/;
const isoDate = /^\d{4}-\d{2}-\d{2}$/;
const isoDateTime =
  /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,6})?)?(Z|[+-]\d{2}:\d{2})$/;

function record(value: unknown): Record<string, unknown> {
  return value && typeof value === "object" && !Array.isArray(value)
    ? value as Record<string, unknown>
    : {};
}

function text(value: unknown, max = 100): string {
  return typeof value === "string" ? value.trim().slice(0, max) : "";
}

function resourceId(value: unknown): string {
  const id = text(value, 36);
  if (id && !uuid.test(id)) throw new ExternalApiError("Recurso inválido");
  return id;
}

function path(value: unknown): string {
  const result = text(value, 200);
  if (result && !fieldPath.test(result)) {
    throw new ExternalApiError(`Ruta de campo inválida: ${result}`);
  }
  return result;
}

function param(value: unknown): string {
  const result = text(value);
  if (result && !paramName.test(result)) {
    throw new ExternalApiError(`Nombre de parámetro inválido: ${result}`);
  }
  return result;
}

/** Normalizes stored agenda settings; unknown keys are dropped. */
export function normalizeAgendaConfig(raw: unknown): AgendaApiConfig {
  const source = record(raw);
  const events = record(source.events);
  const eventFields = record(events.fields);
  const filters = record(source.filters);
  const create = record(source.create);
  const createFields = record(create.fields);
  const cancel = record(source.cancel);
  return {
    events: {
      resource_id: resourceId(events.resource_id),
      list_path: path(events.list_path),
      from_param: param(events.from_param),
      to_param: param(events.to_param),
      filter_param: param(events.filter_param),
      date_format: events.date_format === "datetime" ? "datetime" : "date",
      fields: {
        id: path(eventFields.id),
        start: path(eventFields.start),
        end: path(eventFields.end),
        title: path(eventFields.title),
        filter: path(eventFields.filter),
        status: path(eventFields.status),
        detail: path(eventFields.detail),
      },
    },
    filters: {
      resource_id: resourceId(filters.resource_id),
      list_path: path(filters.list_path),
      value_field: path(filters.value_field),
      label_field: path(filters.label_field),
      label: text(filters.label, 40),
    },
    create: {
      resource_id: resourceId(create.resource_id),
      fields: {
        start: param(createFields.start),
        end: param(createFields.end),
        title: param(createFields.title),
        filter: param(createFields.filter),
        notes: param(createFields.notes),
      },
    },
    cancel: {
      resource_id: resourceId(cancel.resource_id),
      id_param: param(cancel.id_param),
      location: cancel.location === "body" ? "body" : "query",
    },
  };
}

export function readPath(value: unknown, dotted: string): unknown {
  if (!dotted) return value;
  let current = value;
  for (const part of dotted.split(".")) {
    if (Array.isArray(current) && /^\d+$/.test(part)) {
      current = current[Number(part)];
    } else if (current && typeof current === "object") {
      current = (current as Record<string, unknown>)[part];
    } else {
      return undefined;
    }
  }
  return current;
}

function scalar(value: unknown): string {
  if (typeof value === "string") return value.trim();
  if (typeof value === "number" && Number.isFinite(value)) return String(value);
  if (typeof value === "boolean") return value ? "true" : "false";
  return "";
}

function list(body: unknown, listPath: string, what: string): unknown[] {
  const items = readPath(body, listPath);
  if (!Array.isArray(items)) {
    throw new ExternalApiError(
      listPath
        ? `La respuesta no contiene una lista en «${listPath}» (${what})`
        : `La respuesta no es una lista (${what})`,
      502,
      "responded",
    );
  }
  return items;
}

/** Rejects dates that Date.parse would silently normalize (e.g. 2026-02-30). */
function realCalendarDate(value: string): boolean {
  const match = /^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2}))?)?/
    .exec(value);
  if (!match) return false;
  const [year, month, dayOfMonth] = [1, 2, 3].map((i) => Number(match[i]));
  const date = new Date(Date.UTC(year, month - 1, dayOfMonth));
  if (
    date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 ||
    date.getUTCDate() !== dayOfMonth
  ) {
    return false;
  }
  if (match[4] !== undefined) {
    if (Number(match[4]) > 23 || Number(match[5]) > 59) return false;
    if (match[6] !== undefined && Number(match[6]) > 59) return false;
  }
  return true;
}

function validInstant(value: string): boolean {
  if (!isoDate.test(value) && !/^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}/.test(value)) {
    return false;
  }
  return realCalendarDate(value) &&
    !Number.isNaN(Date.parse(value.replace(" ", "T")));
}

/** Maps an upstream listing to agenda events, skipping rows without a valid start. */
export function mapAgendaEvents(
  body: unknown,
  config: AgendaApiConfig,
): { events: AgendaEvent[]; skipped: number; truncated: boolean } {
  const fields = config.events.fields;
  if (!fields.start) {
    throw new ExternalApiError("Configura el campo de inicio de la cita", 409);
  }
  const items = list(body, config.events.list_path, "citas");
  const events: AgendaEvent[] = [];
  let skipped = 0;
  for (const [index, item] of items.entries()) {
    if (events.length >= maxAgendaEvents) break;
    const start = scalar(readPath(item, fields.start)).replace(" ", "T");
    if (!validInstant(start)) {
      skipped++;
      continue;
    }
    const end = fields.end
      ? scalar(readPath(item, fields.end)).replace(" ", "T")
      : "";
    events.push({
      id: (fields.id ? scalar(readPath(item, fields.id)) : "") ||
        `row-${index}`,
      start,
      end: end && validInstant(end) ? end : null,
      title: (fields.title ? scalar(readPath(item, fields.title)) : "")
        .slice(0, 200) || "Cita",
      filter: fields.filter
        ? scalar(readPath(item, fields.filter)).slice(0, 200)
        : "",
      status: fields.status
        ? scalar(readPath(item, fields.status)).slice(0, 60)
        : "",
      detail: fields.detail
        ? scalar(readPath(item, fields.detail)).slice(0, 500)
        : "",
    });
  }
  return {
    events,
    skipped,
    truncated: items.length > events.length + skipped,
  };
}

export function mapAgendaFilters(
  body: unknown,
  config: AgendaApiConfig,
): AgendaFilterOption[] {
  const { list_path, value_field, label_field } = config.filters;
  if (!value_field) {
    throw new ExternalApiError("Configura el campo de valor del filtro", 409);
  }
  const seen = new Set<string>();
  const options: AgendaFilterOption[] = [];
  for (const item of list(body, list_path, "filtros")) {
    const value = scalar(readPath(item, value_field)).slice(0, 200);
    if (!value || seen.has(value)) continue;
    seen.add(value);
    options.push({
      value,
      label: (label_field ? scalar(readPath(item, label_field)) : "")
        .slice(0, 200) || value,
    });
    if (options.length >= maxAgendaEvents) break;
  }
  return options;
}

function day(value: unknown, name: string): string {
  const result = text(value, 40);
  if (!isoDate.test(result) || !realCalendarDate(result)) {
    throw new ExternalApiError(`Fecha ${name} inválida`);
  }
  return result;
}

/** Builds the listing query for an inclusive day range (YYYY-MM-DD). */
export function agendaRangeQuery(
  config: AgendaApiConfig,
  input: { from: unknown; to: unknown; filter?: unknown; offset?: unknown },
): Record<string, string> {
  const from = day(input.from, "inicial");
  const to = day(input.to, "final");
  const days = (Date.parse(to) - Date.parse(from)) / 86_400_000;
  if (days < 0 || days > maxRangeDays) {
    throw new ExternalApiError("Rango de fechas inválido");
  }
  const query: Record<string, string> = {};
  const { from_param, to_param, filter_param, date_format } = config.events;
  if (date_format === "datetime") {
    const offset = text(input.offset, 6);
    const zone = /^[+-]\d{2}:\d{2}$/.test(offset) ? offset : "Z";
    if (from_param) query[from_param] = `${from}T00:00:00${zone}`;
    if (to_param) query[to_param] = `${to}T23:59:59${zone}`;
  } else {
    if (from_param) query[from_param] = from;
    if (to_param) query[to_param] = to;
  }
  const filter = text(input.filter, 200);
  if (filter && filter_param) query[filter_param] = filter;
  return query;
}

export function agendaCreateBody(
  config: AgendaApiConfig,
  input: Record<string, unknown>,
): Record<string, Json> {
  const fields = config.create.fields;
  if (!fields.start) {
    throw new ExternalApiError("Configura el campo de inicio para crear citas");
  }
  const start = text(input.start, 40);
  const end = text(input.end, 40);
  if (
    !isoDateTime.test(start) || !realCalendarDate(start) ||
    Number.isNaN(Date.parse(start))
  ) {
    throw new ExternalApiError("Fecha de inicio inválida");
  }
  if (
    end &&
    (!isoDateTime.test(end) || !realCalendarDate(end) ||
      Date.parse(end) <= Date.parse(start))
  ) {
    throw new ExternalApiError("La hora final debe ser posterior al inicio");
  }
  const body: Record<string, Json> = { [fields.start]: start };
  if (fields.end && end) body[fields.end] = end;
  const title = text(input.title, 200);
  if (fields.title && title) body[fields.title] = title;
  const filter = text(input.filter, 200);
  if (fields.filter && filter) body[fields.filter] = filter;
  const notes = text(input.notes, 1000);
  if (fields.notes && notes) body[fields.notes] = notes;
  return body;
}

export function agendaCancelRequest(
  config: AgendaApiConfig,
  eventId: unknown,
): { query?: Record<string, string>; body?: Record<string, Json> } {
  const id = text(eventId, 200);
  if (!id || id.startsWith("row-")) {
    throw new ExternalApiError(
      "La cita no tiene identificador; configura el campo ID",
    );
  }
  const { id_param, location } = config.cancel;
  if (!id_param) {
    throw new ExternalApiError("Configura el parámetro de identificación");
  }
  return location === "body"
    ? { body: { [id_param]: id } }
    : { query: { [id_param]: id } };
}

/** Resources used by a configuration, for tenant ownership checks. */
export function agendaResourceIds(config: AgendaApiConfig): string[] {
  return [
    config.events.resource_id,
    config.filters.resource_id,
    config.create.resource_id,
    config.cancel.resource_id,
  ].filter((id) => id);
}
