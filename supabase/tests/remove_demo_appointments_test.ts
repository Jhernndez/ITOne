import assert from "node:assert/strict";
import { PGlite } from "npm:@electric-sql/pglite";

Deno.test("demo removal preserves unrelated integrations, bots and schedules", async () => {
  const db = new PGlite();
  try {
    await db.exec(`
      create schema cron;
      create table cron.job(jobid bigint primary key, jobname text);
      create function cron.unschedule(bigint) returns boolean language sql as $$
        delete from cron.job where jobid=$1 returning true
      $$;
      insert into cron.job values(1,'itone-health-confirmation-review'),(2,'other-job');
      create table tenant_api_integrations(id integer primary key);
      create table tenant_api_resources(id integer primary key, integration_id integer
        references tenant_api_integrations(id) on delete cascade);
      create table demo_appointment_integrations(integration_id integer
        references tenant_api_integrations(id) on delete cascade);
      create table demo_appointment_patients(id integer primary key);
      create table demo_appointment_slots(id integer primary key);
      create table demo_appointment_effects(id integer primary key);
      create table demo_health_slots(id integer primary key);
      create table demo_health_requests(id integer primary key, patient_id integer
        references demo_appointment_patients(id));
      create table demo_health_appointments(id integer primary key, request_id integer
        references demo_health_requests(id), slot_id integer references demo_health_slots(id),
        patient_id integer references demo_appointment_patients(id));
      create table whatsapp_bot_bindings(id integer primary key, enabled boolean);
      create table automation_flow_versions(id integer primary key);
      create function dispatch_whatsapp_review_job() returns void language sql as $$ select $$;
      insert into tenant_api_integrations values (1),(2);
      insert into tenant_api_resources values (1,1),(2,2);
      insert into demo_appointment_integrations values (1);
      insert into whatsapp_bot_bindings values (1,true);
      insert into automation_flow_versions values (1);
    `);
    const functions = [
      "review_overdue_demo_health(timestamptz)",
      "demo_health_confirmation_due(timestamptz,timestamptz)",
      "demo_health_change_allowed(timestamptz,timestamptz)",
      "run_demo_health(text,text,jsonb,text)",
      "run_demo_appointments(text,text,jsonb,text)",
      "install_demo_health(uuid,text,text)",
      "seed_demo_health(uuid)",
      "list_demo_agenda(uuid)",
      "list_demo_agenda_before_health(uuid)",
      "install_demo_appointments(uuid,text,text)",
      "install_demo_appointments_v1(uuid,text,text)",
      "seed_demo_agenda(uuid)",
    ];
    for (const signature of functions) {
      await db.exec(`create function ${signature} returns void language sql as $$ select $$`);
    }
    const migration = await Deno.readTextFile(
      new URL("../migrations/20261204170000_remove_demo_appointments.sql", import.meta.url),
    );
    await db.exec("create view unexpected_dependency as select * from demo_health_appointments");
    await assert.rejects(db.exec(`begin; ${migration} commit;`), /depend/);
    await db.exec("rollback");
    assert.equal((await db.query("select * from tenant_api_integrations")).rows.length, 2);
    assert.equal((await db.query("select * from cron.job")).rows.length, 2);
    await db.exec("drop view unexpected_dependency");
    await db.exec(`begin; ${migration} commit;`);
    assert.deepEqual((await db.query("select * from tenant_api_integrations")).rows, [{ id: 2 }]);
    assert.deepEqual((await db.query("select * from tenant_api_resources")).rows, [{ id: 2, integration_id: 2 }]);
    assert.deepEqual((await db.query("select jobname from cron.job")).rows, [{ jobname: "other-job" }]);
    assert.deepEqual((await db.query("select * from whatsapp_bot_bindings")).rows, [{ id: 1, enabled: true }]);
    assert.equal((await db.query("select * from automation_flow_versions")).rows.length, 1);
    const remaining = await db.query<{ name: string | null }>(`
      select to_regclass(name)::text as name from unnest(array[
        'demo_appointment_effects','demo_appointment_integrations','demo_appointment_patients',
        'demo_appointment_slots','demo_health_appointments','demo_health_requests','demo_health_slots'
      ]) as name
    `);
    assert.equal(remaining.rows.every((row) => row.name === null), true);
    assert.equal((await db.query<{ exists: boolean }>(
      "select to_regprocedure('dispatch_whatsapp_review_job()') is not null as exists",
    )).rows[0].exists, true);
  } finally {
    await db.close();
  }
});
