import type { RuntimeNode, RuntimeValue } from "./automation_runtime.ts";

export const patientFields = [
  "name", "document", "eps", "coverage", "last_appointment", "appointment_status", "professional",
] as const;
export type PatientField = typeof patientFields[number];

export function patientAnswer(node: RuntimeNode, answer: string): Record<string, string> {
  const aliases: Record<string, PatientField> = {
    cedula: "document", documento: "document", eps: "eps",
    tipo_atencion: "coverage", tipo: "coverage", nombre_paciente: "name",
  };
  const configured = node.config.patient_field;
  if (configured === "none") return {};
  const field = configured || aliases[node.config.variable];
  if (!field) return {};
  if (!patientFields.some((key) => key === field) ||
      ["last_appointment", "appointment_status", "professional"].includes(field)) {
    throw new Error("Campo de ficha no válido para una respuesta del paciente");
  }
  const value = answer.trim();
  if (!value || value.length > 300) return {};
  if (field === "coverage") {
    if (!["eps", "particular"].includes(value.toLowerCase())) return {};
    return { coverage: value.toLowerCase() === "eps" ? "EPS" : "Particular" };
  }
  return { [field]: value };
}

export function patientApiResult(node: RuntimeNode, result: RuntimeValue): Record<string, string> {
  const values: Record<string, string> = {};
  for (const field of patientFields) {
    const path = node.config[`patient_${field}_path`]?.trim();
    if (!path) continue;
    if (!/^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)*$/.test(path)) {
      throw new Error("Ruta de ficha no válida");
    }
    let value: RuntimeValue = result;
    for (const key of path.split(".")) {
      if (["__proto__", "prototype", "constructor"].includes(key)) throw new Error("Ruta de ficha no válida");
      if (value === null) break;
      if (typeof value !== "object" || Array.isArray(value) || !Object.hasOwn(value, key)) {
        throw new Error(`La API no entregó el campo de ficha configurado: ${path}`);
      }
      value = value[key];
    }
    if (value === null) continue;
    if (typeof value !== "string" || value.length > 300) throw new Error("Dato de ficha no válido en la API");
    if (value.trim()) values[field] = value.trim();
  }
  const status = node.config.patient_appointment_status;
  if (status) {
    if (!["Programada", "Cancelada"].includes(status)) throw new Error("Estado de cita no válido");
    values.appointment_status = status;
  }
  return values;
}
