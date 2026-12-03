import assert from "node:assert/strict";
import { botWorker } from "../whatsapp-bot-worker/index.ts";
import type { RuntimeGraph } from "./automation_runtime.ts";

Deno.test("worker authenticates, sends/persists once, completes skipped jobs and pauses uncertain sends", async () => {
  const original = globalThis.fetch;
  const env = ["WHATSAPP_BOT_WORKER_SECRET", "SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY"];
  const before = env.map((k) => Deno.env.get(k));
  Deno.env.set(env[0], "worker-test-secret");
  Deno.env.set(env[1], "https://example.supabase.co");
  Deno.env.set(env[2], "service-test-key");
  let claims = 0, sends = 0, persisted = 0;
  let enabled = true, uncertain = false, paused = false;
  let useBsuid = false;
  let onboardingMode = "coexistence";
  let finished: string | null = null;
  let effectStatus = "";
  let session: Record<string, unknown> | null = null;
  let inboundText = "Hola";
  let patientCapture: unknown = null;
  let interactiveMode = false;
  let inboundReply: string | null = null;
  let inboundType = "text";
  let replyButtons: {id:string;title:string}[] = [];
  const savedStatuses: string[] = [];
  const graph: RuntimeGraph = {
    schema: 1, nodes: [{ id: "s", kind: "start", config: {} },
      { id: "t", kind: "text", config: { text: "Hola {{contact_name}}" } }, { id: "e", kind: "end", config: {} }],
    edges: [{ from: "s", port: "Siguiente", to: "t" }, { from: "t", port: "Siguiente", to: "e" }],
  };
  const reply = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json" } });
  globalThis.fetch = async (input, init) => {
    const request = new Request(input, init), url = new URL(request.url);
    if (url.hostname === "graph.facebook.com") {
      sends++;
      const body = await request.json();
      if (useBsuid) {
        assert.equal(body.recipient, "US.test-recipient");
        assert.ok(!("to" in body));
      } else {
        assert.equal(body.to, "573001234567");
        assert.ok(!("recipient" in body));
      }
      if (interactiveMode) {
        assert.equal(body.type, "interactive");
        assert.equal(body.interactive.type, "button");
        assert.equal(body.interactive.body.text, "Elige una opción");
        assert.ok(!body.text);
        assert.deepEqual(body.interactive.action.buttons.map((b: {type:string}) => b.type), ["reply", "reply"]);
        replyButtons = body.interactive.action.buttons.map((b: {reply:{id:string;title:string}}) => b.reply);
        assert.deepEqual(replyButtons.map((b) => b.title), ["EPS", "Particular"]);
      } else if (inboundType === "audio") {
        assert.equal(body.text.body, "No envíes audios");
      } else {
        assert.equal(body.text.body, "Hola Empresa");
      }
      if (uncertain) throw new TypeError("network disconnected after send");
      return reply({ messages: [{ id: "wamid.test" }] });
    }
    const table = url.pathname.split("/").at(-1);
    if (url.pathname.includes("/rpc/")) {
      const body = await request.json();
      switch (table) {
        case "claim_whatsapp_bot_job":
          return reply(claims++ === 0 ? { id: "job", tenant_id: "tenant", account_id: "account",
            conversation_id: "conversation", message_id: "message", lease: "lease" } : null);
        case "save_whatsapp_bot_session":
          session = body.p_state;
          savedStatuses.push(body.p_state.status);
          return reply(null);
        case "reserve_whatsapp_bot_effect":
          if (paused) return reply({ message: "Bot pausado", code: "P0001" }, 400);
          effectStatus = "started";
          return reply(null);
        case "finish_whatsapp_bot_job":
          finished = body.p_error ?? "done";
          return reply(null);
        case "capture_whatsapp_patient_profile":
          assert.equal(body.p_job_id, "job");
          assert.equal(body.p_lease, "lease");
          patientCapture = body.p_values;
          return reply(null);
        default: throw new Error(`Unexpected RPC ${table}`);
      }
    }
    if (request.method === "GET") {
      switch (table) {
        case "whatsapp_bot_bindings": return reply([{ enabled, flow_id: "flow", version: 1 }]);
        case "whatsapp_bot_sessions": return reply(session ? [session] : []);
        case "whatsapp_accounts": return reply({ status: "active", onboarding_mode: onboardingMode, phone_number_id: "phone", access_token: "account-test-token" });
        case "whatsapp_conversations": return reply({ contact_id: "contact" });
        case "whatsapp_contacts": return reply({ phone_number: useBsuid ? null : "573001234567",
          whatsapp_user_id: useBsuid ? "US.test-recipient" : null,
          whatsapp_account_id: "account", display_name: "Empresa" });
        case "automation_flow_versions": return reply({ graph });
        case "whatsapp_messages":
          return reply(url.searchParams.has("id")
            ? { body: inboundText, message_type: inboundReply ? "interactive" : inboundType,
              interactive_reply_id: inboundReply, provider_timestamp: new Date().toISOString() }
            : [{ provider_timestamp: new Date().toISOString() }]);
      }
    } else {
      if (table === "whatsapp_messages") { persisted++; return reply(null, 201); }
      if (table === "whatsapp_conversations") return reply(null);
      if (table === "whatsapp_bot_effects") { effectStatus = (await request.json()).status; return reply(null); }
    }
    throw new Error(`Unexpected request: ${request.method} ${url.pathname}`);
  };
  const run = () => botWorker(new Request("https://worker.test", { method: "POST", headers: { "x-bot-secret": "worker-test-secret" } }));
  const reset = () => { claims = 0; session = null; finished = null; effectStatus = ""; };
  try {
    assert.equal((await botWorker(new Request("https://worker.test", { method: "POST" }))).status, 401);
    assert.equal(sends, 0);
    assert.equal((await run()).status, 200);
    assert.equal(sends, 1); assert.equal(persisted, 1); assert.equal(finished, "done");
    assert.equal(effectStatus, "confirmed");
    assert.equal(savedStatuses.at(-1), "completed");
    reset(); enabled = false;
    await run();
    assert.equal(finished, "done"); assert.equal(sends, 1);
    reset(); enabled = true; paused = true;
    await run();
    assert.match(String(finished), /Bot pausado/); assert.equal(sends, 1);
    reset(); paused = false; uncertain = true;
    await run();
    assert.equal(sends, 2); assert.equal(persisted, 1);
    assert.equal(effectStatus, "unknown");
    assert.match(String(finished), /network disconnected/);
    await run();
    assert.equal(sends, 2);
    reset(); uncertain = false; useBsuid = true;
    await run();
    assert.equal(sends, 3); assert.equal(persisted, 2);
    assert.equal(finished, "done"); assert.equal(effectStatus, "confirmed");
    reset();
    inboundText = "DEMO-001";
    graph.nodes[1] = { id: "t", kind: "question", config: { text: "Documento", variable: "cedula" } };
    session = { flow_id: "flow", version: 1, node_id: "t", status: "waiting", variables: {}, steps: 1 };
    await run();
    assert.deepEqual(patientCapture, { document: "DEMO-001" });
    assert.equal(finished, "done");
    graph.nodes[1] = { id: "t", kind: "text", config: { text: "Hola {{contact_name}}" } };
    reset(); useBsuid = false; onboardingMode = "cloud_api";
    await run();
    assert.equal(sends, 4); assert.equal(persisted, 3);
    assert.equal(finished, "done"); assert.equal(effectStatus, "confirmed");
    reset(); interactiveMode = true;
    graph.nodes[1] = { id: "t", kind: "options", config: { text: "Elige una opción", variable: "tipo", options: "EPS|Particular" } };
    graph.edges = [
      { from: "s", port: "Siguiente", to: "t" },
      { from: "t", port: "EPS", to: "e" }, { from: "t", port: "Particular", to: "e" },
    ];
    await run();
    assert.equal(finished, "done");
    assert.equal(savedStatuses.at(-1), "waiting");
    claims = 0;
    inboundReply = replyButtons[1].id;
    inboundText = "Particular";
    await run();
    assert.equal(finished, "done");
    assert.equal(savedStatuses.at(-1), "completed");
    assert.deepEqual(patientCapture, { coverage: "Particular" });
    reset(); interactiveMode = false; inboundReply = null; inboundType = "audio";
    graph.nodes[0].config.audio_message = "No envíes audios";
    session = { flow_id: "flow", version: 1, node_id: "t", status: "waiting", variables: {}, steps: 1 };
    const beforeAudio = sends;
    await run();
    assert.equal(sends,beforeAudio+1);
    assert.equal(savedStatuses.at(-1),"waiting");
    assert.equal(finished,"done");
    claims = 0;
    const pausedSession: Record<string, unknown> = {
      flow_id:"flow",version:1,node_id:"t",status:"human",variables:{},steps:2,
    };
    session = pausedSession;
    await run();
    assert.equal(sends,beforeAudio+1);
  } finally {
    globalThis.fetch = original;
    env.forEach((key, i) => before[i] === undefined ? Deno.env.delete(key) : Deno.env.set(key, before[i]!));
  }
});
