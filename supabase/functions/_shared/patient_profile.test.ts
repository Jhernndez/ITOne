import assert from "node:assert/strict";
import { executeFlow, type RuntimeEffects, type RuntimeGraph, type RuntimeState } from "./automation_runtime.ts";
import { patientAnswer, patientApiResult } from "./patient_profile.ts";

Deno.test("patient mapping captures only accepted answers and successful mapped API fields", async () => {
  const graph: RuntimeGraph = {
    schema: 1,
    nodes: [
      { id: "q", kind: "options", config: { variable: "tipo", options: "EPS|Particular" } },
      { id: "api", kind: "api", config: {
        resource_id: "10000000-0000-0000-0000-000000000001",
        patient_name_path: "body.paciente", patient_last_appointment_path: "body.horario",
        patient_appointment_status: "Programada",
      } },
      { id: "end", kind: "end", config: {} },
    ],
    edges: [
      { from: "q", port: "EPS", to: "api" }, { from: "q", port: "Particular", to: "api" },
      { from: "api", port: "Éxito", to: "end" }, { from: "api", port: "Error", to: "end" },
    ],
  };
  const captured: unknown[] = [];
  let success = true;
  const effects: RuntimeEffects = {
    save: async () => {},
    send: async () => {},
    capturePatient: async (values, source) => { captured.push({ values, source }); },
    api: async () => success
      ? { ok: true, body: { paciente: "Paciente ficticio", horario: "2026-12-10 09:00" } }
      : { ok: false, body: { paciente: "No copiar", horario: "No copiar" } },
  };
  const state = (): RuntimeState => ({
    flow_id: "flow", version: 1, node_id: "q", status: "waiting", variables: {}, steps: 1,
  });
  const first = state();
  await executeFlow(graph, first, "incorrecta", effects);
  assert.equal(first.status, "waiting");
  assert.equal(captured.length, 0);
  await executeFlow(graph, first, "2", effects);
  assert.deepEqual(captured, [
    { source: "bot", values: { coverage: "Particular" } },
    { source: "api", values: { name: "Paciente ficticio", last_appointment: "2026-12-10 09:00", appointment_status: "Programada" } },
  ]);
  captured.length = 0;
  success = false;
  await executeFlow(graph, state(), "EPS", effects);
  assert.deepEqual(captured, [{ source: "bot", values: { coverage: "EPS" } }]);
  assert.deepEqual(patientAnswer({ id: "q", kind: "question", config: { variable: "cedula" } }, "DEMO-001"), { document: "DEMO-001" });
  assert.deepEqual(patientAnswer({ id: "q", kind: "question", config: { variable: "cedula", patient_field: "none" } }, "123456"), {});
  assert.deepEqual(patientAnswer({ id: "q", kind: "question", config: { variable: "acompanante" } }, "123456"), {});
  assert.throws(() => patientApiResult(graph.nodes[1], { body: { horarios: ["disponible"] } }), /no entregó/);
  assert.throws(() => patientApiResult({ id: "api", kind: "api", config: { patient_name_path: "body.__proto__" } }, { body: {} }), /Ruta/);
});
