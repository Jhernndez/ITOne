import assert from "node:assert/strict";
import { PGlite } from "npm:@electric-sql/pglite";

Deno.test("API output_map is validated on publish and OpenAPI documents stay inside the company", async () => {
  const db = new PGlite();
  const tenant = "10000000-0000-0000-0000-000000000001";
  const other = "10000000-0000-0000-0000-000000000002";
  const integration = "20000000-0000-0000-0000-000000000001";
  const foreign = "20000000-0000-0000-0000-000000000002";
  try {
    await db.exec(`
      create role anon; create role authenticated; create role service_role;
      create table tenants(id uuid primary key);
      create table tenant_api_integrations(id uuid primary key,tenant_id uuid);
      grant select on tenant_api_integrations to authenticated;
      create function current_tenant_role(t uuid) returns text language sql stable as $$
        select case when t='${tenant}'::uuid then nullif(current_setting('app.role',true),'') end
      $$;
      create function validate_automation_graph(jsonb,boolean) returns void language plpgsql as $$ begin return; end $$;
      insert into tenants values('${tenant}'),('${other}');
      insert into tenant_api_integrations values('${integration}','${tenant}'),('${foreign}','${other}');
    `);
    await db.exec(await Deno.readTextFile(new URL("../migrations/20261210120000_api_output_map_and_documents.sql", import.meta.url)));
    const graph = (map: string, kind = "api") => JSON.stringify({ nodes: [{ kind, config: { output_map: map } }] });
    await db.query("select validate_automation_graph($1,true)", [graph('{"paciente_nombres":"body.0.nombres"}')]);
    await db.query("select validate_automation_graph($1,false)", [graph("{")]);
    for (const bad of ["{", "[]", '{"1x":"body.a"}', '{"a":"body.__proto__"}', '{"a":"body a"}', '{"a":1}']) {
      await assert.rejects(db.query("select validate_automation_graph($1,true)", [graph(bad)]), /no validos/);
    }
    await assert.rejects(
      db.query("select validate_automation_graph($1,true)", [graph('{"a":"body.a"}', "text")]),
      /no validos/,
    );
    await db.exec(await Deno.readTextFile(new URL("../migrations/20261211120000_api_match_result.sql", import.meta.url)));
    const matched = (config: Record<string, string>, kind = "api") =>
      JSON.stringify({ nodes: [{ kind, config: { output_map: '{"paciente_nombres":"body.0.nombres"}', ...config } }] });
    await db.query("select validate_automation_graph($1,true)", [matched({ match_variable: "paciente_encontrado" })]);
    await db.query("select validate_automation_graph($1,true)", [matched({ match_variable: "", match_path: "bad path" })]);
    for (const bad of [
      { match_variable: "1x" }, { match_variable: "ok", match_path: "body.__proto__" },
      { match_variable: "paciente_nombres" }, { match_variable: "api_result" },
    ] as Record<string, string>[]) {
      await assert.rejects(db.query("select validate_automation_graph($1,true)", [matched(bad)]), /derivado/);
    }
    await assert.rejects(
      db.query("select validate_automation_graph($1,true)", [matched({ match_variable: "ok" }, "text")]),
      /no validos|derivado/,
    );
    const save = (id: string, owner: string) => db.query(
      "insert into tenant_api_documents(integration_id,tenant_id,source,document) values($1,$2,'openapi.json','{\"openapi\":\"3.0.0\"}')",
      [id, owner],
    );
    await db.exec("set role authenticated; select set_config('app.role','tenant_agent',false)");
    await assert.rejects(save(integration, tenant), /row-level security/);
    await db.exec("select set_config('app.role','tenant_admin',false)");
    await assert.rejects(save(foreign, tenant), /row-level security/);
    await assert.rejects(save(foreign, other), /row-level security/);
    await save(integration, tenant);
    await db.exec("select set_config('app.role','tenant_agent',false)");
    assert.equal((await db.query("select * from tenant_api_documents")).rows.length, 1);
    await db.exec("select set_config('app.role','',false)");
    assert.equal((await db.query("select * from tenant_api_documents")).rows.length, 0);
  } finally { await db.close(); }
});
