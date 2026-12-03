alter table public.demo_appointment_patients
  add column eps text not null default 'Sanitas',
  add column coverage text not null default 'EPS' check(coverage in ('EPS','Particular')),
  add column category text not null default 'Titular' check(category in ('Titular','Exento','A','B','C')),
  add column order_kind text not null default 'ambulatoria' check(order_kind in ('ambulatoria','domiciliaria')),
  add column uap text not null default 'Calle 80',
  add column last_session date,
  add column authorized_sessions integer not null default 5 check(authorized_sessions between 1 and 10);

create table public.demo_health_requests (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  patient_code text not null,
  conversation_id uuid not null references public.whatsapp_conversations(id) on delete cascade,
  action text not null check(action in ('Agendar valoración','Continuar terapias','Cancelar/reprogramar')),
  status text not null default 'Borrador'
    check(status in ('Borrador','Espera sábado','Preagendada','Confirmada','Revisión humana','Cancelada')),
  contact_data text check(length(contact_data)<=2000),
  order_validated boolean not null default false,
  offered_ids uuid[] not null default '{}',
  selected_appointment uuid,
  notes text check(length(notes)<=2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(tenant_id,id),
  foreign key(tenant_id,patient_code) references public.demo_appointment_patients(tenant_id,patient_code)
);
create table public.demo_health_slots (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  starts_at timestamptz not null,
  kind text not null check(kind in ('valoracion','terapia')),
  doctor text not null,
  unique(tenant_id,starts_at,kind),
  unique(tenant_id,id)
);
create table public.demo_health_appointments (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  patient_code text not null,
  request_id uuid not null,
  slot_id uuid not null,
  status text not null check(status in ('Preagendada','Activa','Cancelada')),
  created_at timestamptz not null default now(),
  unique(tenant_id,id),
  foreign key(tenant_id,patient_code) references public.demo_appointment_patients(tenant_id,patient_code),
  foreign key(tenant_id,request_id) references public.demo_health_requests(tenant_id,id),
  foreign key(tenant_id,slot_id) references public.demo_health_slots(tenant_id,id)
);
create unique index demo_health_occupied_slot on public.demo_health_appointments(slot_id)
  where status in ('Preagendada','Activa');
create index on public.demo_health_requests(tenant_id,conversation_id);
create index on public.demo_health_appointments(tenant_id,patient_code,status);
alter table public.demo_health_requests enable row level security;
alter table public.demo_health_slots enable row level security;
alter table public.demo_health_appointments enable row level security;
revoke all on public.demo_health_requests,public.demo_health_slots,public.demo_health_appointments
  from public,anon,authenticated;

create function public.seed_demo_health(p_tenant uuid)
returns void language plpgsql security definer set search_path=public as $$
begin
  perform seed_demo_agenda(p_tenant);
  insert into demo_appointment_patients(tenant_id,patient_code,patient_name,eps,coverage,category,order_kind,uap,last_session)
    values
      (p_tenant,'DEMO-003','María Ejemplo','EPS Ejemplo','EPS','B','ambulatoria','Suba',null),
      (p_tenant,'DEMO-004','Pedro Ejemplo','Sanitas','EPS','Titular','domiciliaria','Calle 80',null),
      (p_tenant,'DEMO-005','Diana Ejemplo','Sanitas','EPS','Exento','ambulatoria','Calle 80',current_date-45),
      (p_tenant,'DEMO-006','Carlos Ejemplo','Sanitas','EPS','Titular','ambulatoria','Otra UAP',null),
      (p_tenant,'DEMO-007','Elena Ejemplo','','Particular','Titular','ambulatoria','Calle 80',null),
      (p_tenant,'DEMO-008','Julián Ejemplo','Sanitas','EPS','B','ambulatoria','Suba',null),
      (p_tenant,'DEMO-009','Lucía Ejemplo','Sanitas','EPS','C','ambulatoria','Calle 80',null)
    on conflict do nothing;
  update demo_appointment_patients set category='A'
    where tenant_id=p_tenant and patient_code='DEMO-002' and category='Titular';
  insert into demo_health_slots(tenant_id,starts_at,kind,doctor)
    select p_tenant,((now() at time zone 'America/Bogota')::date+d+v.hour) at time zone 'America/Bogota',
      v.kind,case when v.kind='valoracion' then 'Dra. Laura Ejemplo' else 'Dr. Mateo Ejemplo' end
    from generate_series(1,42) d
    cross join (values
      ('06:30'::time,'valoracion'),('08:00'::time,'terapia'),
      ('10:30'::time,'valoracion'),('11:30'::time,'terapia'),
      ('13:30'::time,'valoracion'),('15:00'::time,'terapia'),
      ('17:30'::time,'valoracion'),('18:30'::time,'terapia')
    ) v(hour,kind)
    where extract(isodow from (now() at time zone 'America/Bogota')::date+d) between 1 and 5
      or (extract(isodow from (now() at time zone 'America/Bogota')::date+d)=6
        and v.kind='terapia' and v.hour<'14:00'::time)
    on conflict do nothing;
end;
$$;
revoke all on function public.seed_demo_health(uuid) from public,anon,authenticated,service_role;

create function public.install_demo_health(p_tenant uuid,p_base_url text,p_key text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare installed jsonb; integration uuid; op text; resource uuid; resources jsonb := '{}';
begin
  installed := install_demo_appointments(p_tenant,p_base_url,p_key);
  integration := (installed->>'integration_id')::uuid;
  perform seed_demo_health(p_tenant);
  foreach op in array array['consultar','crear','datos','validar-orden','citas','seleccionar','preagendar',
    'confirmar','cancelar','espera','observar'] loop
    select id into resource from tenant_api_resources
      where tenant_id=p_tenant and integration_id=integration and path='/salud/'||op;
    if resource is null then
      insert into tenant_api_resources(tenant_id,integration_id,name,path,http_method,
        enabled,enabled_for_automation,allow_automation_writes)
        values(p_tenant,integration,'Agenda temporal - '||op,'/salud/'||op,'POST',true,true,true)
        returning id into resource;
    end if;
    resources := resources || jsonb_build_object(op,resource);
  end loop;
  return jsonb_build_object('resources',resources);
end;
$$;
revoke all on function public.install_demo_health(uuid,text,text) from public,anon,authenticated;
grant execute on function public.install_demo_health(uuid,text,text) to service_role;

create function public.demo_health_change_allowed(p_starts_at timestamptz,p_now timestamptz)
returns boolean language sql stable set search_path=public as $$
  select p_starts_at>=p_now+interval '4 hours'
    and extract(isodow from p_now at time zone 'America/Bogota') between 1 and 5
    and (p_now at time zone 'America/Bogota')::time>='07:00'::time
    and (p_now at time zone 'America/Bogota')::time<'17:00'::time;
$$;
revoke all on function public.demo_health_change_allowed(timestamptz,timestamptz) from public,anon,authenticated,service_role;

create function public.run_demo_health(p_key text,p_action text,p_body jsonb,p_idempotency_key text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare t uuid; patient demo_appointment_patients; req demo_health_requests; result jsonb;
  old_request jsonb; old_response jsonb; old_action text; request_id_value uuid; conv uuid;
  route text; chosen uuid; selected demo_health_appointments; old_slot demo_health_slots;
  slots uuid[] := '{}'; therapy_slots uuid[]; needed integer;
  day_value text; band integer; min_hour integer; max_hour integer; kind_value text;
  summary text; guidance text; before_at timestamptz; profile_time text; professional text;
  local_now timestamp := now() at time zone 'America/Bogota';
begin
  if p_key is null or p_key !~ '^[a-f0-9]{64}$' then raise exception 'Credencial no valida'; end if;
  select tenant_id into t from demo_appointment_integrations where key_hash=sha256(convert_to(p_key,'UTF8'));
  if t is null then raise exception 'Credencial no valida'; end if;
  if jsonb_typeof(p_body) is distinct from 'object' or octet_length(p_body::text)>6000
    or p_action is null or p_action not in ('consultar','crear','datos','validar-orden','citas','seleccionar',
      'preagendar','confirmar','cancelar','espera','observar') then raise exception 'Solicitud de salud no valida'; end if;
  select * into patient from demo_appointment_patients where tenant_id=t and patient_code=p_body->>'cedula'
    and ((coverage='Particular' and lower(trim(p_body->>'eps'))='particular')
      or (coverage='EPS' and lower(trim(eps))=lower(trim(p_body->>'eps'))));
  if patient.patient_code is null then
    return jsonb_build_object('status',404,'body',jsonb_build_object('error','Documento o EPS no encontrado en la agenda temporal'));
  end if;
  if p_action='consultar' then
    route := case when patient.order_kind='domiciliaria' then 'domiciliaria'
      when patient.coverage='EPS' and lower(patient.eps)='sanitas' and patient.uap not in ('Calle 80','Suba') then 'otra_uap'
      when p_body->>'accion'='Continuar terapias' and patient.last_session<local_now::date-30 then 'orden_vencida'
      else 'continuar' end;
    return jsonb_build_object('status',200,'body',jsonb_build_object(
      'ruta',route,'paciente',patient.patient_name,'documento',patient.patient_code,
      'eps',coalesce(nullif(patient.eps,''),'No aplica'),'tipo_atencion',patient.coverage,'categoria',patient.category));
  end if;
  if p_idempotency_key is null or p_idempotency_key !~ '^[A-Za-z0-9._:-]{1,200}$' then
    raise exception 'Se requiere una clave de idempotencia';
  end if;
  perform 1 from tenants where id=t for update;
  select request,response,action into old_request,old_response,old_action
    from demo_appointment_effects where tenant_id=t and key=p_idempotency_key;
  if found then
    if old_request is distinct from p_body or old_action is distinct from 'salud:'||p_action then
      raise exception 'Clave de idempotencia ya utilizada';
    end if;
    return old_response;
  end if;
  if p_action='crear' then
    if coalesce(p_body->>'conversation_id','') !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$'
      or coalesce(p_body->>'accion','') not in ('Agendar valoración','Continuar terapias','Cancelar/reprogramar') then
      raise exception 'Solicitud de salud no valida';
    end if;
    conv := (p_body->>'conversation_id')::uuid;
    if not exists(select 1 from whatsapp_conversations where id=conv and tenant_id=t) then
      raise exception 'Conversacion no disponible';
    end if;
    if p_body->>'accion'<>'Cancelar/reprogramar' and exists(
      select 1 from demo_health_appointments a join demo_health_slots s on s.id=a.slot_id
      where a.tenant_id=t and a.patient_code=patient.patient_code
        and a.status in ('Preagendada','Activa') and s.starts_at>now()
    ) then
      result := jsonb_build_object('status',409,'body',jsonb_build_object('error','El paciente ya tiene programacion; requiere revision'));
    else
      insert into demo_health_requests(tenant_id,patient_code,conversation_id,action)
        values(t,patient.patient_code,conv,p_body->>'accion') returning * into req;
      result := jsonb_build_object('status',200,'body',jsonb_build_object('solicitud_id',req.id));
    end if;
  else
    if coalesce(p_body->>'solicitud_id','') !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' then
      raise exception 'Solicitud de salud no valida';
    end if;
    request_id_value := (p_body->>'solicitud_id')::uuid;
    select * into req from demo_health_requests
      where id=request_id_value and tenant_id=t and patient_code=patient.patient_code for update;
    if req.id is null then raise exception 'Solicitud no disponible'; end if;
    case p_action
    when 'datos' then
      if req.status<>'Borrador' or length(trim(coalesce(p_body->>'datos',''))) not between 1 and 2000 then
        raise exception 'Datos de contacto no validos';
      end if;
      update demo_health_requests set contact_data=trim(p_body->>'datos'),updated_at=now() where id=req.id;
      result := jsonb_build_object('status',200,'body',jsonb_build_object('mensaje','Datos recibidos para revision'));
    when 'validar-orden' then
      if req.status<>'Borrador' or req.action<>'Agendar valoración' or req.contact_data is null
        or not exists(select 1 from whatsapp_messages m where m.tenant_id=t and m.conversation_id=req.conversation_id
          and m.direction='inbound' and m.source='cloud_api' and m.message_type='image'
          and m.media_id is not null and m.original_message_id is null
          and m.created_at>=req.created_at) then
        result := jsonb_build_object('status',422,'body',jsonb_build_object('error','Falta la foto de la orden o los datos para su revision'));
      else
        update demo_health_requests set order_validated=true,updated_at=now() where id=req.id;
        result := jsonb_build_object('status',200,'body',jsonb_build_object('mensaje','Orden revisada por el equipo'));
      end if;
    when 'citas' then
      if req.action<>'Cancelar/reprogramar' or req.status<>'Borrador' then raise exception 'Solicitud no disponible'; end if;
      -- Build the stable list once; subsequent selection resolves against these IDs.
      select array_agg(q.id order by q.starts_at,q.id),string_agg(q.line,E'\n' order by q.starts_at,q.id)
        into slots,summary from (
          select a.id,s.starts_at,(row_number() over(order by s.starts_at,a.id))::text||'. '||
            to_char(s.starts_at at time zone 'America/Bogota','YYYY-MM-DD HH24:MI')||' - '||s.kind||' - '||s.doctor as line
          from demo_health_appointments a join demo_health_slots s on s.id=a.slot_id and s.tenant_id=t
          where a.tenant_id=t and a.patient_code=patient.patient_code and a.status='Activa' and s.starts_at>now()
        ) q;
      if slots is null then
        result := jsonb_build_object('status',404,'body',jsonb_build_object('error','No hay citas activas en este proceso temporal'));
      else
        update demo_health_requests set offered_ids=slots,updated_at=now() where id=req.id;
        result := jsonb_build_object('status',200,'body',jsonb_build_object('resumen',summary));
      end if;
    when 'seleccionar' then
      if req.status<>'Borrador' or req.action<>'Cancelar/reprogramar'
        or coalesce(p_body->>'seleccion','') !~ '^[1-9][0-9]?$' then raise exception 'Seleccion de cita no valida'; end if;
      chosen := req.offered_ids[(p_body->>'seleccion')::integer];
      select * into selected from demo_health_appointments
        where id=chosen and tenant_id=t and patient_code=patient.patient_code and status='Activa';
      if selected.id is null then
        result := jsonb_build_object('status',409,'body',jsonb_build_object('error','La cita cambio o no esta disponible'));
      else
        update demo_health_requests set selected_appointment=chosen,updated_at=now() where id=req.id;
        result := jsonb_build_object('status',200,'body',jsonb_build_object('mensaje','Cita seleccionada'));
      end if;
    when 'espera' then
      if req.status<>'Borrador' or req.action<>'Agendar valoración' then raise exception 'Solicitud no disponible'; end if;
      update demo_health_requests set status='Espera sábado',updated_at=now() where id=req.id;
      result := jsonb_build_object('status',200,'body',jsonb_build_object('mensaje','Solicitud en lista de espera para valoracion el sabado'));
    when 'observar' then
      if req.status not in ('Preagendada','Borrador') or length(trim(coalesce(p_body->>'observacion',''))) not between 1 and 2000 then
        raise exception 'Observacion no valida';
      end if;
      update demo_health_requests set status='Revisión humana',notes=trim(p_body->>'observacion'),updated_at=now() where id=req.id;
      result := jsonb_build_object('status',200,'body',jsonb_build_object('mensaje','No se cancelo ni confirmo ninguna cita; requiere revision humana'));
    when 'preagendar' then
      if req.status<>'Borrador' or (req.action='Agendar valoración' and not req.order_validated)
        or patient.order_kind='domiciliaria'
        or (patient.coverage='EPS' and lower(patient.eps)='sanitas' and patient.uap not in ('Calle 80','Suba'))
        or (req.action='Continuar terapias' and patient.last_session<local_now::date-30)
        or (req.action<>'Cancelar/reprogramar' and exists(
          select 1 from demo_health_appointments a join demo_health_slots s on s.id=a.slot_id
          where a.tenant_id=t and a.patient_code=patient.patient_code
            and a.request_id<>req.id and a.status in ('Preagendada','Activa') and s.starts_at>now()))
        or (req.action='Cancelar/reprogramar' and req.selected_appointment is null) then
        result := jsonb_build_object('status',422,'body',jsonb_build_object('error','La solicitud requiere revision o ya tiene una programacion'));
      else
        day_value := p_body->>'dia';
        band := case p_body->>'franja' when '6:00 a 10:00' then 1 when '10:00 a 13:00' then 2
          when '13:00 a 17:00' then 3 when '17:00 a 20:00' then 4 when '10:00 a 14:00' then 5 else null end;
        if day_value is null or day_value not in ('Lunes a viernes','Sábado') or band is null then
          raise exception 'Preferencia de horario no valida';
        end if;
        if req.action='Agendar valoración' and day_value='Sábado' then
          if p_body->'acepta_valoracion_entre_semana' is distinct from 'true'::jsonb then
            raise exception 'Confirma la valoracion entre semana';
          end if;
          day_value := 'Lunes a viernes';
        end if;
        min_hour := (array[6,10,13,17,10])[band]; max_hour := (array[10,13,17,20,14])[band];
        kind_value := case when req.action='Agendar valoración' then 'valoracion' else 'terapia' end;
        needed := case when req.action='Agendar valoración' then 1+patient.authorized_sessions
          when req.action='Continuar terapias' then patient.authorized_sessions else 1 end;
        if req.selected_appointment is not null then
          select * into selected from demo_health_appointments where id=req.selected_appointment and tenant_id=t
            and patient_code=patient.patient_code and status='Activa';
          select * into old_slot from demo_health_slots where id=selected.slot_id;
          if selected.id is null or not public.demo_health_change_allowed(old_slot.starts_at,now()) then
            result := jsonb_build_object('status',422,'body',jsonb_build_object('error','La reprogramacion requiere revision por horario o anticipacion'));
          end if;
          kind_value := old_slot.kind;
          if kind_value='valoracion' then
            select min(s.starts_at) into before_at from demo_health_appointments a
              join demo_health_slots s on s.id=a.slot_id
              where a.tenant_id=t and a.patient_code=patient.patient_code
                and a.status='Activa' and s.kind='terapia' and s.starts_at>now();
          end if;
        end if;
        if result is null then
          select array_agg(q.id order by q.starts_at) into slots from (
            select s.id,s.starts_at from demo_health_slots s
            where s.tenant_id=t and s.kind=kind_value and s.starts_at>now()
              and (before_at is null or s.starts_at<before_at)
              and extract(hour from s.starts_at at time zone 'America/Bogota')>=min_hour
              and extract(hour from s.starts_at at time zone 'America/Bogota')<max_hour
              and (case when day_value='Sábado' then extract(isodow from s.starts_at at time zone 'America/Bogota')=6
                else extract(isodow from s.starts_at at time zone 'America/Bogota') between 1 and 5 end)
              and not exists(select 1 from demo_health_appointments a where a.slot_id=s.id and a.status in ('Preagendada','Activa'))
            order by s.starts_at limit case when req.action='Agendar valoración' then 1 else needed end
          ) q;
          if req.action='Agendar valoración' and cardinality(slots)=1 then
            select starts_at into before_at from demo_health_slots where id=slots[1];
            select array_agg(q.id order by q.starts_at) into therapy_slots from (
              select s.id,s.starts_at from demo_health_slots s where s.tenant_id=t and s.kind='terapia' and s.starts_at>before_at
                and (case when p_body->>'dia'='Sábado'
                  then extract(isodow from s.starts_at at time zone 'America/Bogota')=6
                  else extract(isodow from s.starts_at at time zone 'America/Bogota') between 1 and 5 end)
                and extract(hour from s.starts_at at time zone 'America/Bogota')>=min_hour
                and extract(hour from s.starts_at at time zone 'America/Bogota')<max_hour
                and not exists(select 1 from demo_health_appointments a where a.slot_id=s.id and a.status in ('Preagendada','Activa'))
              order by s.starts_at limit patient.authorized_sessions
            ) q;
            slots := slots || coalesce(therapy_slots,'{}');
          end if;
          if coalesce(cardinality(slots),0)<>needed then
            result := jsonb_build_object('status',409,'body',jsonb_build_object('error','No hay cupos suficientes para toda la programacion; requiere revision'));
          else
            insert into demo_health_appointments(tenant_id,patient_code,request_id,slot_id,status)
              select t,patient.patient_code,req.id,id,'Preagendada' from unnest(slots) id;
            update demo_health_requests set status='Preagendada',updated_at=now() where id=req.id;
            select string_agg(to_char(s.starts_at at time zone 'America/Bogota','YYYY-MM-DD HH24:MI')||
              ' - '||s.kind||' - '||s.doctor,E'\n' order by s.starts_at) into summary
              from demo_health_slots s where s.id=any(slots);
            result := jsonb_build_object('status',200,'body',jsonb_build_object('resumen',summary,'estado','Preagendada'));
          end if;
        end if;
      end if;
    when 'confirmar' then
      if req.status<>'Preagendada' or p_body->'confirmado' is distinct from 'true'::jsonb then
        raise exception 'La programacion no espera confirmacion';
      end if;
      if exists(select 1 from demo_health_appointments a join demo_health_slots s on s.id=a.slot_id
        where a.tenant_id=t and a.request_id=req.id and a.status='Preagendada' and s.starts_at<=now()) then
        raise exception 'La programacion tiene horarios vencidos; requiere revision';
      end if;
      if req.selected_appointment is not null then
        select s.* into old_slot from demo_health_appointments a join demo_health_slots s on s.id=a.slot_id
          where a.id=req.selected_appointment and a.tenant_id=t and a.patient_code=patient.patient_code and a.status='Activa';
        if old_slot.id is null or not public.demo_health_change_allowed(old_slot.starts_at,now()) then
          raise exception 'La cita original cambio o requiere revision por anticipacion';
        end if;
        update demo_health_appointments set status='Cancelada' where id=req.selected_appointment
          and tenant_id=t and patient_code=patient.patient_code and status='Activa';
        if not found then raise exception 'La cita original cambio; requiere revision'; end if;
      end if;
      update demo_health_appointments set status='Activa' where tenant_id=t and request_id=req.id and status='Preagendada';
      if not found then raise exception 'No hay citas para confirmar'; end if;
      update demo_health_requests set status='Confirmada',updated_at=now() where id=req.id;
      select string_agg(to_char(s.starts_at at time zone 'America/Bogota','YYYY-MM-DD HH24:MI')||
        ' - '||s.kind||' - '||s.doctor,E'\n' order by s.starts_at) into summary
        from demo_health_appointments a join demo_health_slots s on s.id=a.slot_id where a.request_id=req.id and a.tenant_id=t and a.status='Activa';
      select to_char(min(s.starts_at) at time zone 'America/Bogota','YYYY-MM-DD HH24:MI'),
        (array_agg(s.doctor order by s.starts_at))[1] into profile_time,professional
        from demo_health_appointments a join demo_health_slots s on s.id=a.slot_id
        where a.request_id=req.id and a.tenant_id=t and a.status='Activa';
      guidance := case when patient.coverage='Particular' then 'El equipo confirmara contigo la tarifa particular; no se ha calculado ningun cobro.'
        when lower(patient.eps)<>'sanitas' then 'El equipo debe confirmar las condiciones y copagos de tu EPS; no se ha calculado ningun cobro.'
        when patient.category in ('Titular','Exento') then 'Sus citas no generan ningun cobro.'
        when patient.category='C' then 'El dia de valoracion realizar en recepcion el pago en efectivo de $16.850 por las primeras 5 terapias.'
        else 'El dia de valoracion realizar en recepcion el pago en efectivo. El equipo confirmara el valor.' end;
      guidance := guidance||E'\nTraer orden medica. Asistir 15 minutos antes para anunciarse en recepcion. '
        ||'Si no asiste a valoracion o acumula dos inasistencias seguidas, el equipo debe revisar su programacion; este bot no cancela automaticamente. '
        ||'Para cancelar, solicitarlo con 4 horas de anticipacion dentro del horario de atencion. '
        ||'Traer toalla de manos y ropa comoda, usar tapabocas y llevar el cabello recogido. '
        ||'Asistir sin acompanante, excepto menores de edad y adultos mayores.';
      if patient.category='B' then guidance := guidance||' Valoracion Local 203.'; end if;
      result := jsonb_build_object('status',200,'body',jsonb_build_object('resumen',summary,
        'recomendaciones',guidance,'horario',profile_time,'profesional',professional,'estado','Programada'));
    when 'cancelar' then
      select * into selected from demo_health_appointments where id=req.selected_appointment
        and tenant_id=t and patient_code=patient.patient_code and status='Activa';
      select * into old_slot from demo_health_slots where id=selected.slot_id;
      if req.status<>'Borrador' or selected.id is null or p_body->'confirmado' is distinct from 'true'::jsonb
        or not public.demo_health_change_allowed(old_slot.starts_at,now()) then
        result := jsonb_build_object('status',422,'body',jsonb_build_object('error','La cancelacion requiere revision por horario o anticipacion; no se cancelo ninguna cita'));
      else
        update demo_health_appointments set status='Cancelada' where id=selected.id and tenant_id=t;
        update demo_health_requests set status='Cancelada',updated_at=now() where id=req.id;
        select to_char(s.starts_at at time zone 'America/Bogota','YYYY-MM-DD HH24:MI'),s.doctor
          into profile_time,professional from demo_health_appointments a join demo_health_slots s on s.id=a.slot_id
          where a.tenant_id=t and a.patient_code=patient.patient_code and a.status='Activa' and s.starts_at>now()
          order by s.starts_at,a.id limit 1;
        result := jsonb_build_object('status',200,'body',jsonb_build_object(
          'mensaje','La cita seleccionada fue cancelada en la agenda temporal.',
          'estado',case when profile_time is null then 'Cancelada' else 'Programada' end,
          'horario',coalesce(profile_time,to_char(old_slot.starts_at at time zone 'America/Bogota','YYYY-MM-DD HH24:MI')),
          'profesional',coalesce(professional,old_slot.doctor)));
      end if;
    end case;
  end if;
  insert into demo_appointment_effects(tenant_id,key,request,response,action)
    values(t,p_idempotency_key,p_body,result,'salud:'||p_action);
  return result;
end;
$$;
revoke all on function public.run_demo_health(text,text,jsonb,text) from public,anon,authenticated;
grant execute on function public.run_demo_health(text,text,jsonb,text) to service_role;

alter function public.list_demo_agenda(uuid) rename to list_demo_agenda_before_health;
revoke all on function public.list_demo_agenda_before_health(uuid) from public,anon,authenticated;
create function public.list_demo_agenda(p_tenant_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare legacy jsonb; appointments jsonb; requests jsonb;
begin
  legacy := list_demo_agenda_before_health(p_tenant_id);
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',a.id,'starts_at',s.starts_at,'doctor',s.doctor,'kind',s.kind,
    'patient',p.patient_name,'patient_code',a.patient_code,'status',a.status,'eps',p.eps
  ) order by s.starts_at,a.id),'[]'::jsonb) into appointments
    from demo_health_appointments a join demo_health_slots s on s.id=a.slot_id and s.tenant_id=a.tenant_id
    join demo_health_requests r on r.id=a.request_id and r.tenant_id=a.tenant_id
    join whatsapp_conversations c on c.id=r.conversation_id and c.tenant_id=a.tenant_id
    join demo_appointment_patients p on p.tenant_id=a.tenant_id and p.patient_code=a.patient_code
    where a.tenant_id=p_tenant_id and s.starts_at>now()
      and public.can_access_whatsapp_number(p_tenant_id,c.whatsapp_account_id);
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',r.id,'patient',p.patient_name,'patient_code',p.patient_code,'status',r.status,
    'action',r.action,'notes',r.notes,'conversation_id',r.conversation_id,'account_id',c.whatsapp_account_id
  ) order by r.created_at),'[]'::jsonb) into requests
    from demo_health_requests r
    join demo_appointment_patients p on p.tenant_id=r.tenant_id and p.patient_code=r.patient_code
    join whatsapp_conversations c on c.id=r.conversation_id and c.tenant_id=r.tenant_id
    where r.tenant_id=p_tenant_id and r.status in ('Preagendada','Revisión humana','Espera sábado')
      and public.can_access_whatsapp_number(p_tenant_id,c.whatsapp_account_id);
  return legacy || jsonb_build_object('health_appointments',appointments,'health_requests',requests);
end;
$$;
revoke all on function public.list_demo_agenda(uuid) from public,anon;
grant execute on function public.list_demo_agenda(uuid) to authenticated;
