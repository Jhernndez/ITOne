import assert from "node:assert/strict";
import { PGlite } from "npm:@electric-sql/pglite";

Deno.test("validation queue scopes patients/counts, paginates oldest first and rejects stale or duplicate decisions", async () => {
  const db = new PGlite();
  const tenant = "10000000-0000-0000-0000-000000000001";
  const other = "10000000-0000-0000-0000-000000000002";
  const account = "20000000-0000-0000-0000-000000000001";
  const denied = "20000000-0000-0000-0000-000000000002";
  const contact = "30000000-0000-0000-0000-000000000001";
  const conversation = (n: number) => `40000000-0000-0000-0000-${String(n).padStart(12, "0")}`;
  const flow = "50000000-0000-0000-0000-000000000001";
  type Item = { conversation_id: string; requested_at: string; updated_at: string; name: string; patient_fields: {document:{value:string}} };
  type Page = { total: number; items: Item[] };
  try {
    await db.exec(`
      create role anon; create role authenticated; create role service_role;
      create table whatsapp_accounts(id uuid primary key,tenant_id uuid,name text,display_phone_number text);
      create table whatsapp_contacts(id uuid primary key,tenant_id uuid,display_name text,profile_name text,
        phone_number text,whatsapp_user_id text);
      create table whatsapp_conversations(id uuid primary key,tenant_id uuid,whatsapp_account_id uuid,contact_id uuid);
      create table whatsapp_bot_sessions(conversation_id uuid primary key,tenant_id uuid,account_id uuid,
        flow_id uuid,status text,review_pending boolean,updated_at timestamptz,
        node_id text default 'review',version integer default 1);
      create table whatsapp_patient_profiles(tenant_id uuid,account_id uuid,contact_id uuid,fields jsonb);
      create table whatsapp_messages(id uuid,tenant_id uuid,conversation_id uuid,whatsapp_account_id uuid,
        original_message_id text,body text,created_at timestamptz);
      create table automation_flows(id uuid primary key,tenant_id uuid,name text);
      create table decisions(conversation_id uuid,action text,reason text);
      create function current_tenant_role(t uuid) returns text language sql stable as $$
        select case when t='${tenant}'::uuid and coalesce(current_setting('app.active',true),'yes')<>'no' then 'operator' end
      $$;
      create function can_access_whatsapp_number(t uuid,a uuid) returns boolean language sql stable as $$
        select current_tenant_role(t) is not null and a='${account}'::uuid
          and coalesce(current_setting('app.assigned',true),'yes')<>'no'
      $$;
      create function control_whatsapp_bot(p_tenant_id uuid,p_conversation_id uuid,p_action text,p_reason text)
      returns void language plpgsql as $$
      begin
        if p_action='deny' and length(trim(p_reason)) not between 1 and 1000 then
          raise exception 'Indica el motivo de denegacion';
        end if;
        update whatsapp_bot_sessions set status='running',review_pending=false,updated_at=now()
          where conversation_id=p_conversation_id;
        insert into decisions values(p_conversation_id,p_action,p_reason);
      end $$;
      insert into whatsapp_accounts values('${account}','${tenant}','Sede uno','+57001'),
        ('${denied}','${tenant}','No autorizado','+57002');
      insert into whatsapp_contacts values('${contact}','${tenant}','Contacto',null,'+57003',null);
      insert into automation_flows values('${flow}','${tenant}','Agenda');
      insert into whatsapp_patient_profiles values('${tenant}','${account}','${contact}',
        '{"name":{"value":"Paciente ficticio"},"document":{"value":"DEMO-001"},"eps":{"value":"EPS ficticia"}}');
      ${[1,2,3,4,5].map((n) => `
        insert into whatsapp_conversations values('${conversation(n)}','${n === 5 ? other : tenant}',
          '${n === 3 ? denied : account}','${contact}');
        insert into whatsapp_bot_sessions(conversation_id,tenant_id,account_id,flow_id,status,review_pending,updated_at)
        values('${conversation(n)}','${n === 5 ? other : tenant}',
          '${n === 3 ? denied : account}','${flow}','human',${n !== 4},'2026-01-01T00:0${n}:00Z');
      `).join("")}
    `);
    await db.exec(await Deno.readTextFile(new URL("../../migrations/20261203193000_whatsapp_validation_queue.sql", import.meta.url)));
    await db.exec("set role anon");
    await assert.rejects(db.query("select list_whatsapp_validations($1)", [tenant]), /permission denied/);
    await db.exec("reset role; set role authenticated");
    const page = async (limit = 20, offset = 0, id = tenant) => (await db.query<{p:Page}>(
      "select list_whatsapp_validations($1,$2,$3) p", [id,limit,offset])).rows[0].p;
    const first = await page(1);
    assert.equal(first.total, 2);
    assert.equal(first.items.length, 1);
    assert.equal(first.items[0].conversation_id, conversation(1));
    assert.equal(first.items[0].name, "Paciente ficticio");
    assert.equal(first.items[0].patient_fields.document.value, "DEMO-001");
    assert.equal((await page(1,1)).items[0].conversation_id, conversation(2));
    await assert.rejects(page(0), /Paginacion/);
    await assert.rejects(page(101), /Paginacion/);
    await assert.rejects(page(20,-1), /Paginacion/);
    await assert.rejects(page(20,0,other), /No tienes acceso/);
    await db.exec("select set_config('app.assigned','no',false)");
    assert.equal((await page()).total, 0);
    assert.deepEqual((await page()).items, []);
    await db.exec("select set_config('app.assigned','yes',false)");
    const resolve = (id: string, stamp: string | null, action = "approve", reason = "") =>
      db.query("select resolve_whatsapp_validation($1,$2,$3,$4,$5)", [tenant,id,stamp,action,reason]);
    const stamp = first.items[0].updated_at;
    await assert.rejects(resolve(conversation(3),stamp), /No tienes acceso/);
    await assert.rejects(resolve(conversation(4),stamp), /cambio o ya fue resuelta/);
    await assert.rejects(resolve(conversation(1),null), /cambio o ya fue resuelta/);
    await assert.rejects(resolve(conversation(1),stamp,"pause"), /Decision no valida/);
    await assert.rejects(resolve(conversation(1),stamp,"deny"), /motivo/);
    assert.equal((await page()).total, 2);
    await resolve(conversation(1),stamp);
    await assert.rejects(resolve(conversation(1),stamp), /cambio o ya fue resuelta/);
    assert.equal((await page()).total, 1);
    const second = (await page()).items[0];
    await db.exec(`reset role; update whatsapp_bot_sessions set updated_at=updated_at+interval '1 minute'
      where conversation_id='${second.conversation_id}'; set role authenticated`);
    await assert.rejects(resolve(second.conversation_id,second.updated_at), /cambio o ya fue resuelta/);
    const fresh = (await page()).items[0];
    assert.equal(fresh.requested_at, second.requested_at);
    assert.notEqual(fresh.updated_at, second.updated_at);
    await resolve(fresh.conversation_id,fresh.updated_at,"deny","Falta autorización");
    assert.equal((await page()).total, 0);
    await db.exec("select set_config('app.assigned','no',false)");
    await assert.rejects(resolve(conversation(1),stamp), /No tienes acceso/);
    await db.exec("select set_config('app.active','no',false)");
    await assert.rejects(page(), /No tienes acceso/);
    await db.exec("reset role");
    const decisions = (await db.query<{action:string;reason:string}>("select action,reason from decisions")).rows;
    assert.deepEqual(decisions, [
      { action: "approve", reason: "" },
      { action: "deny", reason: "Falta autorización" },
    ]);
    assert.equal((await db.query<{n:number}>(
      "select count(*)::integer n from whatsapp_bot_sessions where conversation_id in ($1,$2) and review_requested_at is not null",
      [conversation(1),conversation(2)])).rows[0].n, 0);
  } finally { await db.close(); }
});
