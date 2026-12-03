import assert from "node:assert/strict";
import { PGlite } from "npm:@electric-sql/pglite";

Deno.test("review decisions wake the worker transactionally and retain cron recovery on dispatch failure", async () => {
  const db = new PGlite();
  try {
    await db.exec(`
      create role anon; create role authenticated; create role service_role;
      create table whatsapp_bot_jobs(id integer primary key, message_id uuid, status text);
      create table dispatches(id integer generated always as identity);
      create function dispatch_whatsapp_bot() returns bigint language plpgsql as $$
      begin
        if current_setting('app.dispatch_failure',true)='yes' then raise exception 'unavailable'; end if;
        insert into dispatches default values;
        return 1;
      end $$;
    `);
    await db.exec(await Deno.readTextFile(new URL("../../migrations/20261203220000_whatsapp_review_dispatch.sql",import.meta.url)));
    await db.exec("insert into whatsapp_bot_jobs values(1,gen_random_uuid(),'pending'),(2,null,'done')");
    assert.equal((await db.query<{n:number}>("select count(*)::int n from dispatches")).rows[0].n,0);
    await db.exec("begin; insert into whatsapp_bot_jobs values(3,null,'pending'); rollback");
    assert.equal((await db.query<{n:number}>("select count(*)::int n from dispatches")).rows[0].n,0);
    await db.exec("insert into whatsapp_bot_jobs values(4,null,'pending')");
    assert.equal((await db.query<{n:number}>("select count(*)::int n from dispatches")).rows[0].n,1);
    await db.exec("select set_config('app.dispatch_failure','yes',false)");
    await db.exec("insert into whatsapp_bot_jobs values(5,null,'pending')");
    assert.equal((await db.query<{status:string}>("select status from whatsapp_bot_jobs where id=5")).rows[0].status,"pending");
    assert.equal((await db.query<{n:number}>("select count(*)::int n from dispatches")).rows[0].n,1);
    for (const role of ["anon","authenticated","service_role"]) {
      assert.equal((await db.query<{allowed:boolean}>(
        "select has_function_privilege($1,'public.dispatch_whatsapp_review_job()','execute') allowed",[role])).rows[0].allowed,false);
    }
  } finally { await db.close(); }
});
