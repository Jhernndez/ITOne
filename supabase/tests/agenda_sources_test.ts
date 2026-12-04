import assert from "node:assert/strict";
import { PGlite } from "npm:@electric-sql/pglite";

Deno.test("agenda settings are readable by members and written only by the backend", async () => {
  const db = new PGlite();
  const tenant = "10000000-0000-0000-0000-000000000001";
  const other = "10000000-0000-0000-0000-000000000002";
  try {
    await db.exec(`
      create role anon; create role authenticated; create role service_role;
      create schema auth; create table auth.users(id uuid primary key);
      create table tenants(id uuid primary key);
      create function current_tenant_role(t uuid) returns text language sql stable as $$
        select case when t='${tenant}'::uuid then nullif(current_setting('app.role',true),'') end
      $$;
      insert into tenants values('${tenant}'),('${other}');
    `);
    await db.exec(await Deno.readTextFile(new URL("../migrations/20261212120000_agenda_sources.sql", import.meta.url)));
    await db.query(
      "insert into tenant_agenda_settings(tenant_id,source_kind,config) values($1,'api','{\"events\":{}}'),($2,'none','{}')",
      [tenant, other],
    );
    await assert.rejects(
      db.query("insert into tenant_agenda_settings(tenant_id,source_kind) values($1,'icloud')", [other]),
      /check/,
    );
    await assert.rejects(
      db.query("update tenant_agenda_settings set config='[]' where tenant_id=$1", [tenant]),
      /check/,
    );
    await db.exec("set role authenticated; select set_config('app.role','operator',false)");
    const visible = await db.query<{ tenant_id: string }>("select tenant_id from tenant_agenda_settings");
    assert.deepEqual(visible.rows.map((row) => row.tenant_id), [tenant]);
    await db.exec("select set_config('app.role','tenant_admin',false)");
    await assert.rejects(
      db.query("update tenant_agenda_settings set source_kind='none' where tenant_id=$1", [tenant]),
      /permission denied/,
    );
    await assert.rejects(
      db.query("insert into tenant_agenda_settings(tenant_id) values($1)", [other]),
      /permission denied/,
    );
    await db.exec("select set_config('app.role','',false)");
    assert.equal((await db.query("select * from tenant_agenda_settings")).rows.length, 0);
  } finally {
    await db.close();
  }
});
