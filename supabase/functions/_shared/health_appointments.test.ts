import assert from "node:assert/strict";
import { PGlite } from "npm:@electric-sql/pglite";

Deno.test("temporary health API enforces EPS, photo review, atomic programs, explicit confirmation and tenant isolation", async () => {
  const db = new PGlite();
  const t = "10000000-0000-0000-0000-000000000001", other = "10000000-0000-0000-0000-000000000002";
  const conv = "20000000-0000-0000-0000-000000000001", foreignConv = "20000000-0000-0000-0000-000000000002";
  const account = "30000000-0000-0000-0000-000000000001";
  const key = "a".repeat(64), foreignKey = "b".repeat(64);
  let serial = 0;
  type Result = {status:number;body:Record<string,string>};
  const run = async (action: string, body: object, secret = key, idem = `health-${++serial}`) =>
    (await db.query<{r:Result}>("select run_demo_health($1,$2,$3,$4) r", [secret,action,JSON.stringify(body),idem])).rows[0].r;
  const identity = {cedula:"DEMO-001",eps:"Sanitas"};
  const create = (patient = identity, action = "Agendar valoración") =>
    run("crear",{...patient,accion:action,conversation_id:conv});
  try {
    await db.exec(`
      create role anon; create role authenticated; create role service_role;
      create table tenants(id uuid primary key);
      create table tenant_api_integrations(id uuid primary key default gen_random_uuid(),tenant_id uuid,
        name text,base_url text,auth_type text,auth_config jsonb,unique(tenant_id,name));
      create table tenant_api_resources(id uuid primary key default gen_random_uuid(),tenant_id uuid,
        integration_id uuid,name text,path text,http_method text,enabled boolean,
        enabled_for_automation boolean,allow_automation_writes boolean);
      create table whatsapp_conversations(id uuid primary key,tenant_id uuid,whatsapp_account_id uuid);
      create table whatsapp_messages(id uuid default gen_random_uuid(),tenant_id uuid,conversation_id uuid,
        direction text,message_type text,media_id text,original_message_id text,
        source text default 'cloud_api',created_at timestamptz default now());
      create function current_tenant_role(p_tenant uuid) returns text language sql as $$
        select case when p_tenant='${t}'::uuid then 'tenant_admin' end
      $$;
      create function can_access_whatsapp_number(p_tenant uuid,p_account uuid) returns boolean language sql as $$
        select p_tenant='${t}'::uuid and p_account='${account}'::uuid
          and coalesce(current_setting('app.assigned',true),'yes')<>'no'
      $$;
      insert into tenants values('${t}'),('${other}');
      insert into whatsapp_conversations values('${conv}','${t}','${account}'),('${foreignConv}','${other}','${account}');
    `);
    for (const migration of ["20261127182000_demo_appointments","20261127183000_demo_agenda","20261203210000_health_appointments"]) {
      await db.exec(await Deno.readTextFile(new URL(`../../migrations/${migration}.sql`,import.meta.url)));
    }
    const policy = async (start: string, now: string) => (await db.query<{ok:boolean}>(
      "select demo_health_change_allowed($1,$2) ok",[start,now])).rows[0].ok;
    assert.equal(await policy("2026-12-07T16:00:00Z","2026-12-07T12:00:00Z"),true);
    assert.equal(await policy("2026-12-07T15:59:59Z","2026-12-07T12:00:00Z"),false);
    assert.equal(await policy("2026-12-07T16:00:00Z","2026-12-07T11:59:59Z"),false);
    assert.equal(await policy("2026-12-08T16:00:00Z","2026-12-07T22:00:00Z"),false);
    assert.equal(await policy("2026-12-13T16:00:00Z","2026-12-12T12:00:00Z"),false);
    await db.exec("set role service_role");
    const install = (tenant: string, secret: string) => db.query<{r:{resources:Record<string,string>}}>(
      "select install_demo_health($1,$2,$3) r",[tenant,"https://demo.supabase.co/functions/v1/demo-appointments",secret]);
    const installed = (await install(t,key)).rows[0].r;
    assert.equal(Object.keys(installed.resources).length,11);
    assert.deepEqual((await install(t,key)).rows[0].r,installed);
    await install(other,foreignKey);
    await assert.rejects(run("consultar",identity,"invalid"),/Credencial/);
    assert.equal((await run("consultar",{...identity,eps:"Otra EPS"})).status,404);
    assert.equal((await run("consultar",{cedula:"DEMO-003",eps:"EPS Ejemplo"})).status,200);
    assert.equal((await run("consultar",{cedula:"DEMO-007",eps:"Particular"})).body.tipo_atencion,"Particular");
    for (const [code,action,route] of [
      ["DEMO-004","Agendar valoración","domiciliaria"],
      ["DEMO-005","Continuar terapias","orden_vencida"],
      ["DEMO-006","Agendar valoración","otra_uap"],
    ]) assert.equal((await run("consultar",{cedula:code,eps:"Sanitas",accion:action})).body.ruta,route);
    await assert.rejects(run("crear",{...identity,accion:"Agendar valoración",conversation_id:foreignConv}),/Conversacion no disponible/);
    const request = await create();
    const payload = {...identity,solicitud_id:request.body.solicitud_id};
    await assert.rejects(run("datos",{...payload,datos:"Ficticios"},foreignKey),/Solicitud no disponible/);
    assert.equal((await run("preagendar",{...payload,dia:"Lunes a viernes",franja:"6:00 a 10:00"})).status,422);
    await run("datos",{...payload,datos:"Todos los datos son ficticios"});
    assert.equal((await run("validar-orden",payload)).status,422);
    await db.exec(`reset role; insert into whatsapp_messages(tenant_id,conversation_id,direction,message_type,media_id)
      values('${t}','${conv}','inbound','image','fake-order-image'); set role service_role`);
    assert.equal((await run("validar-orden",payload)).status,200);
    const bookingBody = {...payload,dia:"Lunes a viernes",franja:"6:00 a 10:00"};
    const prebook = await run("preagendar",bookingBody,key,"prebook");
    assert.equal(prebook.status,200);
    assert.equal(prebook.body.estado,"Preagendada");
    assert.equal(prebook.body.resumen.split("\n").length,6);
    assert.deepEqual(await run("preagendar",bookingBody,key,"prebook"),prebook);
    await assert.rejects(run("preagendar",{...bookingBody,franja:"10:00 a 13:00"},key,"prebook"),/ya utilizada/);
    assert.equal((await create(identity,"Continuar terapias")).status,409);
    await assert.rejects(run("confirmar",{...payload,confirmado:false}),/no espera confirmacion/);
    const confirmation = await run("confirmar",{...payload,confirmado:true},key,"confirm");
    assert.equal(confirmation.status,200);
    assert.match(confirmation.body.recomendaciones,/ningun cobro/);
    assert.ok(confirmation.body.horario.length<=300);
    assert.deepEqual(await run("confirmar",{...payload,confirmado:true},key,"confirm"),confirmation);
    const management = await create(identity,"Cancelar/reprogramar");
    const manageBody = {...identity,solicitud_id:management.body.solicitud_id};
    const list = await run("citas",manageBody);
    assert.equal(list.body.resumen.split("\n").length,6);
    assert.equal((await run("seleccionar",{...manageBody,seleccion:"99"})).status,409);
    assert.equal((await run("seleccionar",{...manageBody,seleccion:"2"})).status,200);
    await db.exec(`reset role;
      create or replace function demo_health_change_allowed(p_starts_at timestamptz,p_now timestamptz)
        returns boolean language sql stable as $$ select true $$;
      set role service_role`);
    const changed = await run("preagendar",{...manageBody,dia:"Lunes a viernes",franja:"6:00 a 10:00"});
    assert.equal(changed.status,200);
    await db.exec("reset role");
    const original = (await db.query<{id:string;status:string}>(
      "select a.id,a.status from demo_health_appointments a join demo_health_requests r on r.selected_appointment=a.id where r.id=$1",
      [management.body.solicitud_id])).rows[0];
    assert.equal(original.status,"Activa");
    await db.exec("set role service_role");
    await run("confirmar",{...manageBody,confirmado:true});
    await db.exec("reset role");
    assert.equal((await db.query<{status:string}>("select status from demo_health_appointments where id=$1",[original.id])).rows[0].status,"Cancelada");
    await db.exec("set role service_role");
    const cancelRequest = await create(identity,"Cancelar/reprogramar");
    const cancelBody = {...identity,solicitud_id:cancelRequest.body.solicitud_id};
    await run("citas",cancelBody);
    await run("seleccionar",{...cancelBody,seleccion:"2"});
    const cancelled = await run("cancelar",{...cancelBody,confirmado:true});
    assert.equal(cancelled.status,200);
    assert.equal(cancelled.body.estado,"Programada");
    const waiting = await create({cedula:"DEMO-009",eps:"Sanitas"});
    const waitingBody = {cedula:"DEMO-009",eps:"Sanitas",solicitud_id:waiting.body.solicitud_id};
    await run("espera",waitingBody);
    assert.equal((await run("preagendar",{...waitingBody,dia:"Sábado",franja:"6:00 a 10:00"})).status,422);
    const therapyIdentity = {cedula:"DEMO-008",eps:"Sanitas"};
    const therapyRequest = await create(therapyIdentity,"Continuar terapias");
    const therapyBody = {...therapyIdentity,solicitud_id:therapyRequest.body.solicitud_id};
    assert.equal((await run("preagendar",{...therapyBody,dia:"Sábado",franja:"17:00 a 20:00"})).status,409);
    await db.exec("reset role");
    assert.equal((await db.query<{n:number}>("select count(*)::integer n from demo_health_appointments where request_id=$1",
      [therapyRequest.body.solicitud_id])).rows[0].n,0);
    await db.exec("set role service_role");
    assert.equal((await run("preagendar",{...therapyBody,dia:"Lunes a viernes",franja:"10:00 a 13:00"})).status,200);
    await run("observar",{...therapyBody,observacion:"No confirma; revisar con un agente"});
    await db.exec("reset role");
    const holds = await db.query<{status:string;n:number}>(
      "select status,count(*)::integer n from demo_health_appointments where request_id=$1 group by status",
      [therapyRequest.body.solicitud_id]);
    assert.deepEqual(holds.rows,[{status:"Preagendada",n:5}]);
    await db.exec("set role service_role");
    const feeIdentity = {cedula:"DEMO-009",eps:"Sanitas"};
    // The waiting request did not reserve anything; a separate therapy request can proceed.
    const feeRequest = await create(feeIdentity,"Continuar terapias");
    const feeBody = {...feeIdentity,solicitud_id:feeRequest.body.solicitud_id};
    await run("preagendar",{...feeBody,dia:"Lunes a viernes",franja:"13:00 a 17:00"});
    const fee = await run("confirmar",{...feeBody,confirmado:true});
    assert.match(fee.body.recomendaciones,/\$16\.850/);
    const saturdayPatient = {cedula:"DEMO-002",eps:"Sanitas"};
    const saturdayRequest = await create(saturdayPatient);
    const saturdayBody = {...saturdayPatient,solicitud_id:saturdayRequest.body.solicitud_id};
    await run("datos",{...saturdayBody,datos:"Datos ficticios de otro paciente"});
    assert.equal((await run("validar-orden",saturdayBody)).status,422);
    await db.exec(`reset role; insert into whatsapp_messages(tenant_id,conversation_id,direction,message_type,media_id)
      values('${t}','${conv}','inbound','image','another-fake-order'); set role service_role`);
    await run("validar-orden",saturdayBody);
    assert.equal((await run("preagendar",{...saturdayBody,dia:"Sábado",franja:"10:00 a 14:00",acepta_valoracion_entre_semana:true})).status,200);
    await db.exec("reset role");
    const saturdaySlots = (await db.query<{kind:string;weekday:number}>(
      `select s.kind,extract(isodow from s.starts_at at time zone 'America/Bogota')::integer weekday
        from demo_health_appointments a join demo_health_slots s on s.id=a.slot_id
        where a.request_id=$1 order by s.starts_at`,[saturdayRequest.body.solicitud_id])).rows;
    assert.equal(saturdaySlots.length,6);
    assert.ok(saturdaySlots.filter((s) => s.kind==="valoracion").every((s) => s.weekday<=5));
    assert.ok(saturdaySlots.filter((s) => s.kind==="terapia").every((s) => s.weekday===6));
    await db.exec("set role authenticated");
    const agenda = (await db.query<{r:{health_appointments:unknown[];health_requests:{status:string}[]}}>(
      "select list_demo_agenda($1) r",[t])).rows[0].r;
    assert.ok(agenda.health_appointments.length>=11);
    assert.ok(agenda.health_requests.some((r) => r.status==="Espera sábado"));
    await db.exec("select set_config('app.assigned','no',false)");
    const scoped = (await db.query<{r:{health_appointments:unknown[];health_requests:unknown[]}}>(
      "select list_demo_agenda($1) r",[t])).rows[0].r;
    assert.deepEqual(scoped.health_appointments,[]);
    assert.deepEqual(scoped.health_requests,[]);
    await assert.rejects(db.query("select * from demo_health_requests"),/permission denied/);
    await assert.rejects(run("consultar",identity),/permission denied/);
  } finally { await db.close(); }
});
