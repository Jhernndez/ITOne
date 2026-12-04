import assert from "node:assert/strict";
import {
  agendaCancelRequest,
  agendaCreateBody,
  agendaRangeQuery,
  mapAgendaEvents,
  mapAgendaFilters,
  normalizeAgendaConfig,
} from "./agenda.ts";

const resource = "30000000-0000-0000-0000-000000000001";

function config(extra: Record<string, unknown> = {}) {
  return normalizeAgendaConfig({
    events: {
      resource_id: resource,
      list_path: "data",
      from_param: "desde",
      to_param: "hasta",
      filter_param: "doctor",
      fields: {
        id: "id",
        start: "inicio",
        end: "fin",
        title: "paciente.nombre",
        filter: "doctor.nombre",
        status: "estado",
      },
    },
    filters: {
      resource_id: resource,
      value_field: "id",
      label_field: "nombre",
      label: "Doctor",
    },
    create: {
      resource_id: resource,
      fields: { start: "inicio", end: "fin", title: "motivo", filter: "doctor_id" },
    },
    cancel: { resource_id: resource, id_param: "id" },
    ...extra,
  });
}

Deno.test("agenda config rejects unsafe paths, parameters and resources", () => {
  assert.throws(
    () => normalizeAgendaConfig({ events: { list_path: "data items" } }),
    /Ruta de campo/,
  );
  assert.throws(
    () => normalizeAgendaConfig({ create: { fields: { start: "a b" } } }),
    /parámetro/,
  );
  assert.throws(
    () => normalizeAgendaConfig({ events: { resource_id: "../x" } }),
    /Recurso/,
  );
  const empty = normalizeAgendaConfig({ unknown: true, events: "x" });
  assert.equal(empty.events.resource_id, "");
  assert.equal(empty.events.date_format, "date");
  assert.equal(empty.cancel.location, "query");
});

Deno.test("agenda maps upstream appointments and doctor filters", () => {
  const body = {
    data: [
      {
        id: 7,
        inicio: "2026-12-14 09:00",
        fin: "2026-12-14T09:30:00-05:00",
        paciente: { nombre: "Cita control" },
        doctor: { nombre: "Dra. Ruiz" },
        estado: "confirmada",
      },
      { id: 8, inicio: "mañana" },
      { inicio: "2026-12-15", fin: "x" },
    ],
  };
  const result = mapAgendaEvents(body, config());
  assert.equal(result.skipped, 1);
  assert.equal(result.truncated, false);
  assert.deepEqual(result.events[0], {
    id: "7",
    start: "2026-12-14T09:00",
    end: "2026-12-14T09:30:00-05:00",
    title: "Cita control",
    filter: "Dra. Ruiz",
    status: "confirmada",
    detail: "",
  });
  assert.equal(result.events[1].id, "row-2");
  assert.equal(result.events[1].end, null);
  assert.equal(result.events[1].title, "Cita");
  assert.throws(() => mapAgendaEvents({ data: {} }, config()), /lista en «data»/);

  const options = mapAgendaFilters(
    [{ id: 1, nombre: "Dra. Ruiz" }, { id: 1, nombre: "dup" }, { id: 2 }, {}],
    config(),
  );
  assert.deepEqual(options, [
    { value: "1", label: "Dra. Ruiz" },
    { value: "2", label: "2" },
  ]);
});

Deno.test("agenda builds range queries and write requests", () => {
  assert.deepEqual(
    agendaRangeQuery(config(), { from: "2026-12-14", to: "2026-12-20", filter: "1" }),
    { desde: "2026-12-14", hasta: "2026-12-20", doctor: "1" },
  );
  const withTime = normalizeAgendaConfig({
    events: { from_param: "start", to_param: "end", date_format: "datetime" },
  });
  assert.deepEqual(
    agendaRangeQuery(withTime, { from: "2026-12-01", to: "2026-12-31", offset: "-05:00" }),
    { start: "2026-12-01T00:00:00-05:00", end: "2026-12-31T23:59:59-05:00" },
  );
  assert.throws(
    () => agendaRangeQuery(config(), { from: "2026-12-20", to: "2026-12-14" }),
    /Rango/,
  );
  assert.throws(
    () => agendaRangeQuery(config(), { from: "2025-01-01", to: "2026-12-31" }),
    /Rango/,
  );
  assert.throws(() => agendaRangeQuery(config(), { from: "hoy", to: "2026-12-14" }), /inicial/);
  assert.throws(
    () => agendaRangeQuery(config(), { from: "2026-02-01", to: "2026-02-30" }),
    /final/,
  );
  assert.throws(
    () => agendaCreateBody(config(), { start: "2026-02-30T09:00:00-05:00" }),
    /inicio/,
  );
  assert.equal(
    mapAgendaEvents({ data: [{ id: 1, inicio: "2026-02-30 09:00" }] }, config())
      .skipped,
    1,
  );

  assert.deepEqual(
    agendaCreateBody(config(), {
      start: "2026-12-14T09:00:00-05:00",
      end: "2026-12-14T09:30:00-05:00",
      title: " Control ",
      filter: "1",
      notes: "sin campo",
    }),
    {
      inicio: "2026-12-14T09:00:00-05:00",
      fin: "2026-12-14T09:30:00-05:00",
      motivo: "Control",
      doctor_id: "1",
    },
  );
  assert.throws(
    () =>
      agendaCreateBody(config(), {
        start: "2026-12-14T09:00:00-05:00",
        end: "2026-12-14T08:00:00-05:00",
      }),
    /posterior/,
  );
  assert.throws(() => agendaCreateBody(config(), { start: "2026-12-14" }), /inicio/);

  assert.deepEqual(agendaCancelRequest(config(), "7"), { query: { id: "7" } });
  assert.deepEqual(
    agendaCancelRequest(config({ cancel: { resource_id: resource, id_param: "cita", location: "body" } }), "7"),
    { body: { cita: "7" } },
  );
  assert.throws(() => agendaCancelRequest(config(), "row-1"), /identificador/);
});
