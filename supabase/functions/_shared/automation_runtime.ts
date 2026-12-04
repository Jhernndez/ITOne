import { patientAnswer, patientApiResult } from "./patient_profile.ts";

export interface RuntimeNode {
  id: string;
  kind: string;
  config: Record<string, string>;
}
export interface RuntimeGraph {
  schema: number;
  nodes: RuntimeNode[];
  edges: { from: string; port: string; to: string }[];
}
export type RuntimeValue = string | number | boolean | null | RuntimeValue[] | { [key: string]: RuntimeValue };
export interface RuntimeState {
  flow_id: string;
  version: number;
  node_id: string;
  variables: Record<string, RuntimeValue>;
  status: "running" | "waiting" | "human" | "completed" | "error";
  steps: number;
}
export interface RuntimeReplyButton {
  id: string;
  title: string;
}
export type RuntimeInput = string | { text: string; replyId: string };
export interface RuntimeEffects {
  save(state: RuntimeState): Promise<void>;
  capturePatient?(values: Record<string, string>, source: "bot" | "api"): Promise<void>;
  send(text: string, step: number, buttons?: RuntimeReplyButton[]): Promise<void>;
  api(resourceId: string, query: Record<string, string | number | boolean | null>, body: RuntimeValue, step: number): Promise<RuntimeValue>;
}

function valueAt(value: RuntimeValue, path: string): RuntimeValue {
  for (const part of path.split(".")) {
    if (["__proto__", "prototype", "constructor"].includes(part) ||
      value === null || typeof value !== "object" || !Object.hasOwn(value, part)) {
      throw new Error(`Variable no disponible: ${path}`);
    }
    if (Array.isArray(value)) {
      if (!/^(0|[1-9][0-9]*)$/.test(part)) throw new Error(`Variable no disponible: ${path}`);
      value = value[Number(part)];
    } else value = value[part];
  }
  return value;
}

const variablePattern = /^[a-zA-Z][a-zA-Z0-9_]{0,39}$/;
const pathPattern = /^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)*$/;
const blockedKeys = ["__proto__", "prototype", "constructor"];

export function outputMap(raw: string | undefined): [string, string][] {
  if (!raw?.trim()) return [];
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    throw new Error("Los datos que se guardan de la API no son válidos");
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error("Los datos que se guardan de la API no son válidos");
  }
  const entries = Object.entries(parsed);
  if (entries.length > 20) throw new Error("Guarda como máximo 20 datos por bloque API");
  for (const [variable, path] of entries) {
    if (!variablePattern.test(variable) || typeof path !== "string" || !pathPattern.test(path) ||
        path.split(".").some((part) => blockedKeys.includes(part))) {
      throw new Error("Los datos que se guardan de la API no son válidos");
    }
  }
  return entries as [string, string][];
}

export interface ApiMatch {
  variable: string;
  path: string;
}

// Derived result: "si" only when the list at `path` holds exactly one record.
export function apiMatch(config: Record<string, string>): ApiMatch | null {
  const variable = config.match_variable?.trim();
  if (!variable) return null;
  const path = config.match_path?.trim() || "body";
  if (!variablePattern.test(variable) || !pathPattern.test(path) ||
      path.split(".").some((part) => blockedKeys.includes(part))) {
    throw new Error("Resultado derivado de la API no válido");
  }
  return { variable, path };
}

export function matchOutcome(result: RuntimeValue, path: string): "si" | "no" | null {
  const list = optionalValueAt(result, path);
  if (!Array.isArray(list)) return null;
  if (list.length === 0) return "no";
  const [item] = list;
  return list.length === 1 && item !== null && typeof item === "object" && !Array.isArray(item) ? "si" : null;
}

// Responses vary: absent fields, empty lists and nulls become empty text instead of failing.
export function optionalValueAt(value: RuntimeValue, path: string): RuntimeValue {
  for (const part of path.split(".")) {
    if (value === null || typeof value !== "object" || blockedKeys.includes(part) ||
        !Object.hasOwn(value, part)) return "";
    if (Array.isArray(value)) {
      if (!/^(0|[1-9][0-9]*)$/.test(part)) return "";
      value = value[Number(part)];
    } else value = value[part];
  }
  return value ?? "";
}

export function render(text: string, variables: Record<string, RuntimeValue>): string {
  return text.replace(/\{\{([a-zA-Z][a-zA-Z0-9_.]*)\}\}/g, (_, key: string) => {
    const value = valueAt(variables, key);
    return typeof value === "string" ? value : JSON.stringify(value);
  });
}

function payload(raw: string | undefined, variables: Record<string, RuntimeValue>): Record<string, RuntimeValue> {
  const parsed: unknown = JSON.parse(raw?.trim() || "{}");
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error("Los parámetros API deben ser un objeto JSON");
  }
  function resolve(value: unknown): RuntimeValue {
    if (typeof value === "string") return render(value, variables);
    if (Array.isArray(value)) return value.map(resolve);
    if (value && typeof value === "object") {
      return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, resolve(v)]));
    }
    if (value === null || typeof value === "number" || typeof value === "boolean") return value;
    throw new Error("Valor JSON no compatible");
  }
  return resolve(parsed) as Record<string, RuntimeValue>;
}

function dynamicOptions(n: RuntimeNode, variables: Record<string, RuntimeValue>): {label: string; value: string}[] {
  const source = n.config.options_source;
  if (!source || !/^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)*$/.test(source)) {
    throw new Error("Fuente de opciones no válida");
  }
  const labelKey = n.config.option_label;
  const valueKey = n.config.option_value;
  if (!labelKey || !valueKey || !/^[a-zA-Z][a-zA-Z0-9_]*$/.test(labelKey) ||
      !/^[a-zA-Z][a-zA-Z0-9_]*$/.test(valueKey)) {
    throw new Error("Campos de opciones no válidos");
  }
  const options = valueAt(variables, source);
  if (!Array.isArray(options)) throw new Error("La fuente de opciones debe ser una lista");
  const choices = options.slice(0, 3).map((item) => {
    if (!item || typeof item !== "object" || Array.isArray(item) ||
        !Object.hasOwn(item, labelKey) || !Object.hasOwn(item, valueKey)) {
      throw new Error("Faltan campos en las opciones");
    }
    const label = item[labelKey], value = item[valueKey];
    if (typeof label !== "string" || !label.trim() || label.length > 200 ||
        typeof value !== "string" || !value.trim() || value.length > 200) {
      throw new Error("Opciones no válidas");
    }
    return { label: label.trim(), value };
  });
  if (new Set(choices.map((choice) => choice.label.toLocaleLowerCase())).size !== choices.length ||
      new Set(choices.map((choice) => choice.value)).size !== choices.length) {
    throw new Error("Las opciones deben tener etiquetas y valores únicos");
  }
  return choices;
}

function choicesFor(n: RuntimeNode, state: RuntimeState): {label: string; value: string}[] {
  return n.config.options_mode === "dynamic" ? dynamicOptions(n, state.variables) :
    (n.config.options ?? "").split("|").map((v) => v.trim()).filter(Boolean)
      .map((value) => ({ label: value, value }));
}

async function sendChoices(
  text: string, choices: {label: string}[], state: RuntimeState, effects: RuntimeEffects,
) {
  const native = choices.length >= 1 && choices.length <= 3 &&
    Array.from(text).length <= 1024 && choices.every((c) =>
      Array.from(c.label).length <= 20 && !/[\r\n*_~`]|\p{Extended_Pictographic}/u.test(c.label)
    ) && new Set(choices.map((c) => c.label.toLocaleLowerCase())).size === choices.length;
  const token = native ? crypto.randomUUID() : null;
  if (token) state.variables._itone_button_token = token;
  else delete state.variables._itone_button_token;
  const message = native ? text : `${text}\n${choices.map((c, i) => `${i + 1}. ${c.label}`).join("\n")}`;
  if (!text.trim() || Array.from(message).length > 4096) throw new Error("Mensaje vacío o demasiado largo");
  await effects.save(state);
  await effects.send(message, state.steps, token
    ? choices.map((c, i) => ({ id: `itone:${token}:${i + 1}`, title: c.label }))
    : undefined);
}

export async function executeFlow(
  graph: RuntimeGraph, state: RuntimeState, input: RuntimeInput | null, effects: RuntimeEffects,
) {
  if (graph.schema !== 1 || graph.nodes.length > 60 || graph.edges.length > 180) {
    throw new Error("Formato de flujo no compatible");
  }
  const node = () => {
    const n = graph.nodes.find((n) => n.id === state.node_id);
    if (!n) throw new Error("Bloque no disponible");
    return n;
  };
  const next = (port: string) => {
    const matches = graph.edges.filter((e) => e.from === state.node_id && e.port === port);
    if (matches.length !== 1) throw new Error(`Salida no configurada: ${port}`);
    state.node_id = matches[0].to;
  };
  if (["human", "error", "completed"].includes(state.status)) return;
  if (input !== null && typeof input !== "string" && state.status !== "waiting") return;
  if (state.status === "waiting") {
    if (input === null) return;
    const n = node();
    if (!["question", "options"].includes(n.kind)) throw new Error("Espera de respuesta no válida");
    const text = (typeof input === "string" ? input : input.text).trim();
    const options = n.kind === "options" ? choicesFor(n, state) : [];
    const choice = n.kind === "options" ? options.find((v, i) =>
      typeof input === "string"
        ? v.label.toLocaleLowerCase() === text.toLocaleLowerCase() || String(i + 1) === text
        : typeof state.variables._itone_button_token === "string" &&
          input.replyId === `itone:${state.variables._itone_button_token}:${i + 1}`
    ) : typeof input === "string" && text ? { label: text, value: text } : undefined;
    if (!choice) {
      if (++state.steps > 1000) throw new Error("La sesión alcanzó el límite de 1000 pasos");
      if (n.kind === "options") {
        await sendChoices("Selecciona una opción:", options, state, effects);
      } else {
        await effects.save(state);
        await effects.send(render(n.config.text ?? "", state.variables), state.steps);
      }
      await effects.save(state);
      return;
    }
    state.variables[n.config.variable] = choice.value;
    delete state.variables._itone_button_token;
    const captured = patientAnswer(n, choice.label);
    if (Object.keys(captured).length) await effects.capturePatient?.(captured, "bot");
    state.status = "running";
    next(n.kind === "options" && n.config.options_mode !== "dynamic" ? choice.value : "Siguiente");
    await effects.save(state);
  }
  for (let count = 0; count < 30; count++) {
    if (++state.steps > 1000) throw new Error("La sesión alcanzó el límite de 1000 pasos");
    const n = node();
    switch (n.kind) {
      case "start":
        next("Siguiente");
        break;
      case "text":
      case "question":
      case "options": {
        const text = render(n.config.text ?? "", state.variables);
        if (n.kind === "options") {
          const options = choicesFor(n, state);
          if (!options.length && n.config.options_mode === "dynamic") {
            next("Sin opciones");
            break;
          }
          await sendChoices(text, options, state, effects);
        } else {
          if (!text.trim() || text.length > 4096) throw new Error("Mensaje vacío o demasiado largo");
          await effects.save(state);
          await effects.send(text, state.steps);
        }
        if (n.kind === "text") next("Siguiente");
        else {
          state.status = "waiting";
          await effects.save(state);
          return;
        }
        break;
      }
      case "condition": {
        const key = n.config.variable;
        if (!Object.hasOwn(state.variables, key)) throw new Error(`Variable no disponible: ${key}`);
        const value = state.variables[key];
        next(String(value).trim().toLocaleLowerCase() === n.config.equals?.trim().toLocaleLowerCase() ? "Sí" : "No");
        break;
      }
      case "api": {
        if (!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(n.config.resource_id ?? "")) {
          throw new Error("Selecciona un recurso API real antes de activar el flujo");
        }
        const variable = n.config.result_variable || "api_result";
        if (!/^[a-zA-Z][a-zA-Z0-9_]{0,39}$/.test(variable)) throw new Error("Variable de resultado no válida");
        const path = n.config.result_path?.trim();
        if (path && !/^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)*$/.test(path)) {
          throw new Error("Ruta de resultado no válida");
        }
        const outputs = outputMap(n.config.output_map);
        const match = apiMatch(n.config);
        if (match && (match.variable === variable || outputs.some(([name]) => name === match.variable))) {
          throw new Error("El resultado derivado usa el nombre de otro dato de la API");
        }
        const parameters = payload(n.config.query, state.variables);
        const query: Record<string, string | number | boolean | null> = {};
        for (const [key, value] of Object.entries(parameters)) {
          if (value !== null && typeof value === "object") throw new Error("La consulta API solo admite valores simples");
          query[key] = value;
        }
        const body = payload(n.config.body, state.variables);
        await effects.save(state);
        // The adapter routes explicit rejections to Error; ambiguous writes throw and pause.
        const result = await effects.api(n.config.resource_id, query, body, state.steps);
        const record = result !== null && typeof result === "object" && !Array.isArray(result) ? result : null;
        // Read-only upstream failures (timeout, connection) only continue by Error when the block opts in.
        if (record?.transport_error === true && !match) {
          throw new Error(typeof record.error === "string" ? record.error : "La API externa no respondió");
        }
        const failed = record?.ok === false;
        const found = match && !failed ? matchOutcome(result, match.path) : null;
        const rejected = failed || (match !== null && found === null);
        const usable = !rejected && found !== "no";
        if (usable) {
          const captured = patientApiResult(n, result);
          if (Object.keys(captured).length) await effects.capturePatient?.(captured, "api");
        }
        state.variables[variable] = path && usable ? valueAt(result, path) : result;
        for (const [name, outputPath] of outputs) {
          state.variables[name] = usable ? optionalValueAt(result, outputPath) : "";
        }
        if (match) state.variables[match.variable] = found ?? "";
        next(rejected ? "Error" : "Éxito");
        break;
      }
      case "review":
      case "handoff":
        state.status = "human";
        await effects.save(state);
        return;
      case "end":
        state.status = "completed";
        await effects.save(state);
        return;
      default:
        throw new Error(`Bloque no compatible: ${n.kind}`);
    }
    await effects.save(state);
  }
  throw new Error("El flujo alcanzó 30 pasos sin esperar una respuesta; revisa sus ciclos");
}
