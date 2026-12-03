import assert from "node:assert/strict";
import { PGlite } from "npm:@electric-sql/pglite";
import { executeFlow, type RuntimeEffects, type RuntimeGraph, type RuntimeReplyButton, type RuntimeState } from "./automation_runtime.ts";
import { normalizeMessages } from "./whatsapp_webhook.ts";

function fixture(options = "EPS|Particular", text = "Elige una opción") {
  const graph: RuntimeGraph = {
    schema: 1,
    nodes: [
      { id: "s", kind: "start", config: {} },
      { id: "o", kind: "options", config: { text, variable: "tipo", options } },
      { id: "q", kind: "question", config: { text: "Documento", variable: "cedula" } },
      { id: "end", kind: "end", config: {} },
    ],
    edges: [
      { from: "s", port: "Siguiente", to: "o" },
      ...options.split("|").map((port) => ({ from: "o", port, to: "q" })),
      { from: "q", port: "Siguiente", to: "end" },
    ],
  };
  const state: RuntimeState = { flow_id: "flow", version: 1, node_id: "s", status: "running", variables: {}, steps: 0 };
  const sent: { text: string; buttons?: RuntimeReplyButton[] }[] = [];
  const captures: unknown[] = [];
  const effects: RuntimeEffects = {
    save: async () => {},
    send: async (text, _step, buttons) => { sent.push({ text, buttons }); },
    capturePatient: async (values) => { captures.push(values); },
    api: async () => null,
  };
  return { graph, state, sent, effects, captures };
}

Deno.test("native buttons round-trip by current prompt identity, not untrusted title or an old menu", async () => {
  const f = fixture();
  await executeFlow(f.graph, f.state, { text: "EPS", replyId: "itone:old:1" }, f.effects);
  assert.equal(f.sent.length, 0);
  await executeFlow(f.graph, f.state, null, f.effects);
  assert.equal(f.sent[0].text, "Elige una opción");
  assert.deepEqual(f.sent[0].buttons?.map((b) => b.title), ["EPS", "Particular"]);
  const old = f.sent[0].buttons![0].id;
  assert.ok(old.length <= 256);
  await executeFlow(f.graph, f.state, { text: "EPS", replyId: "itone:old:1" }, f.effects);
  assert.equal(f.state.node_id, "o");
  assert.equal(f.captures.length, 0);
  const current = f.sent.at(-1)!.buttons![1].id;
  assert.notEqual(current, old);
  const [message] = normalizeMessages("messages", { messages: [{
    id: "in", from: "573000000000", type: "interactive",
    interactive: { type: "button_reply", button_reply: { id: current, title: "Particular" } },
  }] });
  assert.equal(message.body, "Particular");
  assert.equal(message.interactive_reply_id, current);
  await executeFlow(f.graph, f.state, { text: "changed-title", replyId: current }, f.effects);
  assert.equal(f.state.node_id, "q");
  assert.equal(f.state.variables.tipo, "Particular");
  assert.deepEqual(f.captures, [{ coverage: "Particular" }]);
  await executeFlow(f.graph, f.state, { text: "EPS", replyId: old }, f.effects);
  assert.equal(f.state.node_id, "q");
  assert.ok(!Object.hasOwn(f.state.variables, "cedula"));
  await executeFlow(f.graph, f.state, "DEMO-001", f.effects);
  assert.equal(f.state.status, "completed");
  assert.equal(f.state.variables.cedula, "DEMO-001");
});

Deno.test("button thresholds preserve text menus without truncation and keep typed selections", async () => {
  for (const [options, body, native] of [
    ["A".repeat(20) + "|B", "Elige", true],
    ["A".repeat(21) + "|B", "Elige", false],
    ["A|B|C", "T".repeat(1024), true],
    ["A|B|C", "T".repeat(1025), false],
    ["A|B|C|D", "Elige", false],
    ["*EPS*|Particular", "Elige", false],
  ] as const) {
    const f = fixture(options, body);
    await executeFlow(f.graph, f.state, null, f.effects);
    assert.equal(Boolean(f.sent[0].buttons), native);
    if (!native) assert.equal(f.sent[0].text,
      `${body}\n${options.split("|").map((label, i) => `${i + 1}. ${label}`).join("\n")}`);
    await executeFlow(f.graph, f.state, "2", f.effects);
    assert.equal(f.state.variables.tipo, options.split("|")[1]);
  }
  const dynamic = fixture();
  dynamic.graph.nodes[1].config = {
    text: "Horario", variable: "slot", options_mode: "dynamic",
    options_source: "slots", option_label: "label", option_value: "id",
  };
  dynamic.graph.edges = dynamic.graph.edges.filter((e) => e.from !== "o");
  dynamic.graph.edges.push({ from: "o", port: "Siguiente", to: "q" });
  dynamic.state.variables.slots = [{ id: "slot-one", label: "09:00" }, { id: "slot-two", label: "10:00" }];
  await executeFlow(dynamic.graph, dynamic.state, null, dynamic.effects);
  await executeFlow(dynamic.graph, dynamic.state, {
    text: "10:00", replyId: dynamic.sent[0].buttons![1].id,
  }, dynamic.effects);
  assert.equal(dynamic.state.variables.slot, "slot-two");
});

Deno.test("button identity ingestion is atomic, account-scoped and service-only", async () => {
  const db = new PGlite();
  const account = "10000000-0000-0000-0000-000000000001";
  const other = "10000000-0000-0000-0000-000000000002";
  try {
    await db.exec(`
      create role anon; create role authenticated; create role service_role;
      create table whatsapp_messages(whatsapp_account_id uuid,provider_message_id text,
        direction text,message_type text,original_message_id text,primary key(whatsapp_account_id,provider_message_id));
      create function ingest_whatsapp_messages(p_account_id uuid,p_messages jsonb) returns jsonb language plpgsql as $$
      begin
        insert into whatsapp_messages select p_account_id,value->>'provider_message_id','inbound','interactive',null
          from jsonb_array_elements(p_messages) on conflict do nothing;
        return '{"inserted":1}'::jsonb;
      end $$;
      insert into whatsapp_messages values('${other}','in','inbound','interactive',null);
    `);
    await db.exec(await Deno.readTextFile(new URL("../../migrations/20261203185000_whatsapp_reply_buttons.sql", import.meta.url)));
    await db.exec("set role authenticated");
    await assert.rejects(db.query("select ingest_whatsapp_messages($1,'[]')", [account]), /permission denied/);
    await db.exec("reset role; set role service_role");
    await assert.rejects(db.query("select ingest_whatsapp_messages_before_buttons($1,'[]')", [account]), /permission denied/);
    const messages = JSON.stringify([{ provider_message_id: "in", interactive_reply_id: "itone:token:1" }]);
    await db.query("select ingest_whatsapp_messages($1,$2)", [account,messages]);
    await db.query("select ingest_whatsapp_messages($1,$2)", [account,messages]);
    await assert.rejects(db.query("select ingest_whatsapp_messages($1,$2)", [
      account, JSON.stringify([{ provider_message_id: "bad", interactive_reply_id: "x".repeat(257) }]),
    ]), /check constraint/);
    await db.exec("reset role");
    const rows = await db.query<{whatsapp_account_id:string;interactive_reply_id:string|null}>(
      "select whatsapp_account_id,interactive_reply_id from whatsapp_messages order by whatsapp_account_id");
    assert.equal(rows.rows.length, 2);
    assert.equal(rows.rows[0].interactive_reply_id, "itone:token:1");
    assert.equal(rows.rows[1].interactive_reply_id, null);
  } finally { await db.close(); }
});
