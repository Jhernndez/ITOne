import assert from "node:assert/strict";
import { PGlite } from "npm:@electric-sql/pglite";

Deno.test("unanswered health confirmations enter human review after 30 business minutes without cancelling appointments", async () => {
  const db = new PGlite();
  const tenant = "10000000-0000-0000-0000-000000000001";
  const conv = "20000000-0000-0000-0000-000000000001";
  const request = "30000000-0000-0000-0000-000000000001";
  const account = "40000000-0000-0000-0000-000000000001";
  const flow = "50000000-0000-0000-0000-000000000001";
  const since = "2026-12-04T21:45:00Z"; // Friday, 16:45 in Bogota.
  try {
    await db.exec(`
      create role anon; create role authenticated; create role service_role;
      create table whatsapp_conversations(id uuid primary key,tenant_id uuid);
      create table demo_health_requests(id uuid primary key,tenant_id uuid,conversation_id uuid,
        status text,notes text,updated_at timestamptz);
      create table whatsapp_bot_sessions(conversation_id uuid primary key,tenant_id uuid,account_id uuid,
        flow_id uuid,version integer,node_id text,variables jsonb,status text,review_pending boolean,
        review_requested_at timestamptz,error text,updated_at timestamptz);
      create table whatsapp_bot_jobs(conversation_id uuid,status text);
      create table whatsapp_bot_bindings(tenant_id uuid,account_id uuid,flow_id uuid,version integer,enabled boolean);
      create table whatsapp_messages(tenant_id uuid,conversation_id uuid,direction text,source text,
        original_message_id text,created_at timestamptz);
      create table automation_flow_versions(tenant_id uuid,flow_id uuid,version integer,graph jsonb);
      create table demo_health_appointments(status text);
      create schema cron;
      create table cron.jobs(name text,schedule text,command text);
      create function cron.schedule(text,text,text) returns bigint language sql as $$
        insert into cron.jobs values($1,$2,$3) returning 1::bigint
      $$;
      insert into whatsapp_conversations values('${conv}','${tenant}');
      insert into demo_health_requests values('${request}','${tenant}','${conv}','Preagendada',null,'${since}');
      insert into whatsapp_bot_sessions values('${conv}','${tenant}','${account}','${flow}',1,'confirmation',
        '{"solicitud":{"body":{"solicitud_id":"${request}"}}}','waiting',false,null,null,'${since}');
      insert into whatsapp_bot_bindings values('${tenant}','${account}','${flow}',1,true);
      insert into automation_flow_versions values('${tenant}','${flow}',1,'{"nodes":[
        {"id":"confirmation","kind":"options","config":{"inactivity_review":"business_30m","timeout_review_node":"pending_review"}},
        {"id":"pending_review","kind":"review","config":{}}
      ]}');
      insert into demo_health_appointments values('Preagendada'),('Activa');
    `);
    await db.exec(await Deno.readTextFile(new URL("../../migrations/20261203211000_health_confirmation_timeout.sql", import.meta.url)));
    const due = async (start: string, end: string) => (await db.query<{r:boolean}>(
      "select demo_health_confirmation_due($1,$2) r",[start,end])).rows[0].r;
    assert.equal(await due(since,"2026-12-07T12:14:59Z"),false);
    assert.equal(await due(since,"2026-12-07T12:15:00Z"),true);
    assert.equal(await due("2026-12-04T22:00:00Z","2026-12-07T12:00:00Z"),false);
    assert.equal(await due("2026-12-07T11:50:00Z","2026-12-07T12:29:59Z"),false);
    assert.equal(await due("2026-12-07T11:50:00Z","2026-12-07T12:30:00Z"),true);
    assert.equal(await due("2026-12-05T12:00:00Z","2026-12-06T22:00:00Z"),false);
    const review = async (now = "2026-12-07T12:15:00Z") =>
      (await db.query<{r:number}>("select review_overdue_demo_health($1) r",[now])).rows[0].r;
    assert.equal(await review("2026-12-07T12:14:59Z"),0);
    await db.exec(`insert into whatsapp_bot_jobs values('${conv}','pending')`);
    assert.equal(await review(),0);
    await db.exec("delete from whatsapp_bot_jobs");
    await db.exec(`insert into whatsapp_messages values('${tenant}','${conv}','inbound','cloud_api',null,'2026-12-07T12:05:00Z')`);
    assert.equal(await review(),0);
    await db.exec("delete from whatsapp_messages; update whatsapp_bot_sessions set status='human'");
    assert.equal(await review(),0);
    await db.exec("update whatsapp_bot_sessions set status='waiting'; update whatsapp_bot_bindings set enabled=false");
    assert.equal(await review(),0);
    await db.exec("update whatsapp_bot_bindings set enabled=true; update whatsapp_bot_sessions set node_id='another_question'");
    assert.equal(await review(),0);
    await db.exec("update whatsapp_bot_sessions set node_id='confirmation'; update demo_health_requests set tenant_id=gen_random_uuid()");
    assert.equal(await review(),0);
    await db.exec(`update demo_health_requests set tenant_id='${tenant}'`);
    assert.equal(await review(),1);
    assert.equal(await review(),0);
    const session = (await db.query<{status:string;node_id:string;review_pending:boolean}>(
      "select status,node_id,review_pending from whatsapp_bot_sessions")).rows[0];
    assert.deepEqual(session,{status:"human",node_id:"pending_review",review_pending:true});
    const req = (await db.query<{status:string;notes:string}>("select status,notes from demo_health_requests")).rows[0];
    assert.equal(req.status,"Revisión humana");
    assert.match(req.notes,/30 minutos/);
    assert.deepEqual((await db.query<{status:string}>("select status from demo_health_appointments order by status")).rows,
      [{status:"Activa"},{status:"Preagendada"}]);
    for (const role of ["anon","authenticated"]) {
      await db.exec(`set role ${role}`);
      await assert.rejects(review(),/permission denied/);
      await db.exec("reset role");
    }
    await db.exec("set role service_role");
    assert.equal(await review(),0);
  } finally { await db.close(); }
});
