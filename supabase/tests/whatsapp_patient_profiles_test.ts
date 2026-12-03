import assert from "node:assert/strict";
import { PGlite } from "npm:@electric-sql/pglite";

Deno.test("patient profiles isolate company and number, preserve corrections and validate job leases", async () => {
  const db = new PGlite();
  const tenant = "10000000-0000-0000-0000-000000000001";
  const other = "10000000-0000-0000-0000-000000000002";
  const account = "20000000-0000-0000-0000-000000000001";
  const deniedAccount = "20000000-0000-0000-0000-000000000002";
  const contact = "30000000-0000-0000-0000-000000000001";
  const conversation = "40000000-0000-0000-0000-000000000001";
  const deniedConversation = "40000000-0000-0000-0000-000000000002";
  const message = "50000000-0000-0000-0000-000000000001";
  const job = "60000000-0000-0000-0000-000000000001";
  const lease = "70000000-0000-0000-0000-000000000001";
  try {
    await db.exec(`
      create role anon; create role authenticated; create role service_role;
      create table tenants(id uuid primary key);
      create table whatsapp_accounts(id uuid primary key);
      create table whatsapp_contacts(id uuid primary key,tenant_id uuid,created_at timestamptz default now(),
        display_name text,profile_name text,phone_number text,whatsapp_user_id text);
      create table whatsapp_conversations(id uuid primary key,tenant_id uuid,whatsapp_account_id uuid,contact_id uuid,
        status text default 'open',last_message_at timestamptz,updated_at timestamptz default now());
      create table whatsapp_messages(id uuid primary key,tenant_id uuid,conversation_id uuid,whatsapp_account_id uuid,
        direction text,body text,message_type text,original_message_id text,created_at timestamptz default now());
      create table whatsapp_bot_sessions(conversation_id uuid,tenant_id uuid,status text);
      create table whatsapp_bot_jobs(id uuid primary key,tenant_id uuid,account_id uuid,conversation_id uuid,
        message_id uuid,lease uuid,status text);
      create table whatsapp_bot_bindings(account_id uuid,tenant_id uuid,enabled boolean);
      create function can_access_whatsapp_number(t uuid,a uuid) returns boolean language sql stable as $$
        select t='${tenant}'::uuid and a='${account}'::uuid
          and coalesce(current_setting('app.allowed',true),'yes')<>'no'
      $$;
      create function validate_automation_graph(jsonb,boolean) returns void language plpgsql as $$ begin return; end $$;
      insert into tenants values('${tenant}'),('${other}');
      insert into whatsapp_accounts values('${account}'),('${deniedAccount}');
      insert into whatsapp_contacts(id,tenant_id) values('${contact}','${tenant}');
      insert into whatsapp_conversations(id,tenant_id,whatsapp_account_id,contact_id) values
        ('${conversation}','${tenant}','${account}','${contact}'),
        ('${deniedConversation}','${tenant}','${deniedAccount}','${contact}');
      insert into whatsapp_messages(id,tenant_id,conversation_id,whatsapp_account_id,direction,body,message_type)
        values('${message}','${tenant}','${conversation}','${account}','inbound','DEMO-001','text');
      insert into whatsapp_bot_jobs values('${job}','${tenant}','${account}','${conversation}','${message}','${lease}','processing');
      insert into whatsapp_bot_bindings values('${account}','${tenant}',true);
    `);
    await db.exec(await Deno.readTextFile(new URL("../migrations/20261203170000_whatsapp_patient_profiles.sql", import.meta.url)));
    await db.exec("set role authenticated");
    const read = async () => (await db.query<{p:{revision:number;fields:Record<string,{value:string;source:string}>}}>(
      "select get_whatsapp_patient_profile($1,$2) p", [tenant,conversation])).rows[0].p;
    assert.equal((await read()).revision, 0);
    await assert.rejects(db.query("select get_whatsapp_patient_profile($1,$2)", [tenant,deniedConversation]), /No tienes acceso/);
    await assert.rejects(db.query("select get_whatsapp_patient_profile($1,$2)", [other,conversation]), /No tienes acceso/);
    await assert.rejects(db.query("select capture_whatsapp_patient_profile($1,$2,'{}','bot')", [job,lease]), /permission denied/);
    await assert.rejects(db.query("select write_whatsapp_patient_fields($1,'{}','manual',null)", [conversation]), /permission denied/);
    await db.exec("reset role; set role service_role");
    const capture = (values: object, secret = lease) => db.query(
      "select capture_whatsapp_patient_profile($1,$2,$3,'bot')", [job,secret,JSON.stringify(values)]);
    await assert.rejects(capture({ document: "DEMO-001" }, job), /pausado/);
    await capture({ document: "DEMO-001", coverage: "eps" });
    await db.exec("reset role; set role authenticated");
    const current = await read();
    assert.equal(current.fields.document.value, "DEMO-001");
    assert.equal(current.fields.coverage.value, "EPS");
    await assert.rejects(db.query("select save_whatsapp_patient_profile($1,$2,'{\"eps\":\"Ficticia\"}',0,null)", [tenant,conversation]), /cambio/);
    await assert.rejects(db.query("select save_whatsapp_patient_profile($1,$2,'{\"eps\":\"Ficticia\"}',$3,$4)", [tenant,conversation,current.revision,job]), /origen/);
    await db.query("select save_whatsapp_patient_profile($1,$2,'{\"document\":\"CORREGIDO\"}',$3,$4)", [tenant,conversation,current.revision,message]);
    await db.exec("reset role; set role service_role");
    await capture({ document: "OTRO", eps: "EPS ficticia" });
    await db.exec("reset role; set role authenticated");
    assert.equal((await read()).fields.document.value, "CORREGIDO");
    assert.equal((await read()).fields.document.source, "history");
    const rows = await db.query<{v:Record<string,unknown>}>("select list_whatsapp_patient_conversations($1,$2) v", [tenant,account]);
    assert.equal(rows.rows.length, 1);
    assert.equal(rows.rows[0].v.preview, "DEMO-001");
    await assert.rejects(db.query("select list_whatsapp_patient_conversations($1,$2)", [tenant,deniedAccount]), /No tienes acceso/);
    await db.exec("select set_config('app.allowed','no',false)");
    assert.equal((await db.query("select * from whatsapp_patient_profiles")).rows.length, 0);
    await assert.rejects(read(), /No tienes acceso/);
    await db.exec("reset role; update whatsapp_bot_bindings set enabled=false; set role service_role");
    await assert.rejects(capture({ eps: "No guardar" }), /pausado/);
    await db.exec("reset role");
    await assert.rejects(db.query("select validate_automation_graph($1,true)", [
      JSON.stringify({ nodes: [{ kind: "api", config: { patient_name_path: "body.__proto__" } }] }),
    ]), /Ruta de ficha/);
  } finally { await db.close(); }
});
