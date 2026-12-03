create table public.whatsapp_patient_profiles (
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  account_id uuid not null references public.whatsapp_accounts(id) on delete cascade,
  contact_id uuid not null references public.whatsapp_contacts(id) on delete cascade,
  fields jsonb not null default '{}',
  revision integer not null default 1,
  updated_at timestamptz not null default now(),
  primary key(account_id,contact_id)
);
alter table public.whatsapp_patient_profiles enable row level security;
revoke all on public.whatsapp_patient_profiles from public,anon,authenticated;
grant select on public.whatsapp_patient_profiles to authenticated;
create policy "assigned team reads patient profiles" on public.whatsapp_patient_profiles
  for select to authenticated using (public.can_access_whatsapp_number(tenant_id,account_id));

create function public.write_whatsapp_patient_fields(
  p_conversation uuid,p_values jsonb,p_source text,p_message uuid default null
) returns void language plpgsql security definer set search_path=public as $$
declare c whatsapp_conversations; k text; v jsonb; patch jsonb := '{}'; text_value text;
begin
  select * into strict c from whatsapp_conversations where id=p_conversation;
  if jsonb_typeof(p_values) is distinct from 'object' or octet_length(p_values::text)>6000
    or p_source is null or p_source not in ('bot','api','manual','history') then raise exception 'Ficha no valida'; end if;
  for k,v in select key,value from jsonb_each(p_values) loop
    if k not in ('name','document','eps','coverage','last_appointment','appointment_status','professional')
      or jsonb_typeof(v) not in ('string','null') then raise exception 'Campo de paciente no valido'; end if;
    text_value := nullif(trim(v #>> '{}'),'');
    if length(text_value)>300 then raise exception 'Dato de paciente demasiado largo'; end if;
    if k='coverage' and text_value is not null then
      text_value := case lower(text_value) when 'eps' then 'EPS' when 'particular' then 'Particular' else null end;
      if text_value is null then raise exception 'Tipo de atencion no valido'; end if;
    end if;
    if k='appointment_status' and text_value is not null
      and text_value not in ('Programada','Cancelada') then raise exception 'Estado de cita no valido'; end if;
    patch := patch || jsonb_build_object(k,jsonb_build_object(
      'value',text_value,'source',p_source,'message_id',p_message,'updated_at',now()));
  end loop;
  if patch='{}'::jsonb then return; end if;
  insert into whatsapp_patient_profiles(tenant_id,account_id,contact_id)
    values(c.tenant_id,c.whatsapp_account_id,c.contact_id) on conflict do nothing;
  perform 1 from whatsapp_patient_profiles where account_id=c.whatsapp_account_id and contact_id=c.contact_id for update;
  if p_source in ('bot','api') then
    select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into patch from jsonb_each(patch) e
      where not exists(select 1 from whatsapp_patient_profiles p
        where p.account_id=c.whatsapp_account_id and p.contact_id=c.contact_id
          and e.key in ('name','document','eps','coverage')
          and p.fields->e.key->>'source' in ('manual','history'));
  end if;
  if patch<>'{}'::jsonb then
    update whatsapp_patient_profiles set fields=fields || patch,revision=revision+1,updated_at=now()
      where account_id=c.whatsapp_account_id and contact_id=c.contact_id;
  end if;
end;
$$;
revoke all on function public.write_whatsapp_patient_fields(uuid,jsonb,text,uuid) from public,anon,authenticated,service_role;

create function public.get_whatsapp_patient_profile(p_tenant_id uuid,p_conversation_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare c whatsapp_conversations; p whatsapp_patient_profiles; since timestamptz;
begin
  select * into c from whatsapp_conversations where id=p_conversation_id and tenant_id=p_tenant_id;
  if c.id is null or not public.can_access_whatsapp_number(p_tenant_id,c.whatsapp_account_id) then
    raise exception 'No tienes acceso a esta ficha';
  end if;
  select * into p from whatsapp_patient_profiles where account_id=c.whatsapp_account_id and contact_id=c.contact_id;
  select created_at into since from whatsapp_contacts where id=c.contact_id and tenant_id=c.tenant_id;
  return jsonb_build_object('fields',coalesce(p.fields,'{}'),'revision',coalesce(p.revision,0),
    'patient_since',since);
end;
$$;
revoke all on function public.get_whatsapp_patient_profile(uuid,uuid) from public,anon;
grant execute on function public.get_whatsapp_patient_profile(uuid,uuid) to authenticated;

create function public.save_whatsapp_patient_profile(
  p_tenant_id uuid,p_conversation_id uuid,p_values jsonb,p_expected_revision integer,p_message_id uuid default null
) returns jsonb language plpgsql security definer set search_path=public as $$
declare c whatsapp_conversations; revision_value integer;
begin
  select * into c from whatsapp_conversations where id=p_conversation_id and tenant_id=p_tenant_id for update;
  if c.id is null or not public.can_access_whatsapp_number(p_tenant_id,c.whatsapp_account_id) then
    raise exception 'No tienes acceso a esta ficha';
  end if;
  -- Serialize edits across conversations for the same contact and number.
  perform 1 from whatsapp_contacts where id=c.contact_id for update;
  select revision into revision_value from whatsapp_patient_profiles
    where account_id=c.whatsapp_account_id and contact_id=c.contact_id for update;
  if p_expected_revision is distinct from coalesce(revision_value,0) then
    raise exception 'La ficha cambio. Actualiza antes de guardar';
  end if;
  if p_message_id is not null and not exists(select 1 from whatsapp_messages
    where id=p_message_id and tenant_id=c.tenant_id and conversation_id=c.id
      and whatsapp_account_id=c.whatsapp_account_id and direction='inbound' and original_message_id is null) then
    raise exception 'Mensaje de origen no disponible';
  end if;
  perform write_whatsapp_patient_fields(c.id,p_values,case when p_message_id is null then 'manual' else 'history' end,p_message_id);
  return get_whatsapp_patient_profile(p_tenant_id,c.id);
end;
$$;
revoke all on function public.save_whatsapp_patient_profile(uuid,uuid,jsonb,integer,uuid) from public,anon;
grant execute on function public.save_whatsapp_patient_profile(uuid,uuid,jsonb,integer,uuid) to authenticated;

create function public.capture_whatsapp_patient_profile(p_job_id uuid,p_lease uuid,p_values jsonb,p_source text)
returns void language plpgsql security definer set search_path=public as $$
declare j whatsapp_bot_jobs; c whatsapp_conversations;
begin
  select conv.* into c from whatsapp_conversations conv
    join whatsapp_bot_jobs job on job.conversation_id=conv.id where job.id=p_job_id for update of conv;
  select * into j from whatsapp_bot_jobs where id=p_job_id and lease=p_lease and status='processing' for update;
  if j.id is null or c.id is null or c.tenant_id<>j.tenant_id or c.whatsapp_account_id<>j.account_id
    or p_source is null or p_source not in ('bot','api')
    or not exists(select 1 from whatsapp_bot_bindings where account_id=j.account_id and tenant_id=j.tenant_id and enabled)
    or exists(select 1 from whatsapp_bot_sessions where conversation_id=c.id and status in ('human','error')) then
    raise exception 'Bot pausado o ejecucion no disponible';
  end if;
  perform 1 from whatsapp_contacts where id=c.contact_id for update;
  perform write_whatsapp_patient_fields(c.id,p_values,p_source,j.message_id);
end;
$$;
revoke all on function public.capture_whatsapp_patient_profile(uuid,uuid,jsonb,text) from public,anon,authenticated;
grant execute on function public.capture_whatsapp_patient_profile(uuid,uuid,jsonb,text) to service_role;

create function public.list_whatsapp_patient_conversations(p_tenant_id uuid,p_account_id uuid)
returns setof jsonb language plpgsql stable security definer set search_path=public as $$
begin
  if not public.can_access_whatsapp_number(p_tenant_id,p_account_id) then
    raise exception 'No tienes acceso a este numero';
  end if;
  return query
    select jsonb_build_object(
      'id',c.id,'status',c.status,'last_message_at',c.last_message_at,'updated_at',c.updated_at,
      'whatsapp_contacts',jsonb_build_object('id',contact.id,'display_name',contact.display_name,
        'profile_name',contact.profile_name,'phone_number',contact.phone_number,'whatsapp_user_id',contact.whatsapp_user_id,
        'patient_name',p.fields->'name'->>'value'),
      'preview',latest.body,'preview_type',latest.message_type,'bot_status',s.status,
      'bot_enabled',coalesce(b.enabled,false))
    from whatsapp_conversations c
    join whatsapp_contacts contact on contact.id=c.contact_id and contact.tenant_id=c.tenant_id
    left join whatsapp_patient_profiles p on p.account_id=c.whatsapp_account_id
      and p.contact_id=c.contact_id and p.tenant_id=c.tenant_id
    left join whatsapp_bot_sessions s on s.conversation_id=c.id and s.tenant_id=c.tenant_id
    left join whatsapp_bot_bindings b on b.account_id=c.whatsapp_account_id and b.tenant_id=c.tenant_id
    left join lateral (
      select m.body,m.message_type from whatsapp_messages m
      where m.conversation_id=c.id and m.tenant_id=c.tenant_id and m.whatsapp_account_id=c.whatsapp_account_id
        and m.original_message_id is null
      order by m.created_at desc,m.id desc limit 1
    ) latest on true
    where c.tenant_id=p_tenant_id and c.whatsapp_account_id=p_account_id
    order by c.updated_at desc,c.id;
end;
$$;
revoke all on function public.list_whatsapp_patient_conversations(uuid,uuid) from public,anon;
grant execute on function public.list_whatsapp_patient_conversations(uuid,uuid) to authenticated;

alter function public.validate_automation_graph(jsonb,boolean) rename to validate_automation_graph_before_patient;
revoke all on function public.validate_automation_graph_before_patient(jsonb,boolean) from public,anon,authenticated,service_role;
create function public.validate_automation_graph(p_graph jsonb,p_publish boolean)
returns void language plpgsql set search_path=public as $$
declare n jsonb; k text; v jsonb;
begin
  perform validate_automation_graph_before_patient(p_graph,p_publish);
  for n in select value from jsonb_array_elements(p_graph->'nodes') loop
    for k,v in select key,value from jsonb_each(n->'config') loop
      if k='patient_field' and v #>> '{}'<>'' then
        if n->>'kind' not in ('question','options')
          or v #>> '{}' not in ('none','name','document','eps','coverage') then
          raise exception 'Campo de ficha no valido';
        end if;
      elsif k='patient_appointment_status' and v #>> '{}'<>'' then
        if n->>'kind'<>'api' or v #>> '{}' not in ('Programada','Cancelada') then
          raise exception 'Estado de cita no valido';
        end if;
      elsif k like 'patient_%_path' and v #>> '{}'<>'' then
        if n->>'kind'<>'api'
          or k not in ('patient_name_path','patient_document_path','patient_eps_path',
            'patient_coverage_path','patient_last_appointment_path','patient_appointment_status_path','patient_professional_path')
          or v #>> '{}' !~ '^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)*$'
          or exists(select 1 from unnest(string_to_array(v #>> '{}','.')) part
            where part in ('__proto__','prototype','constructor')) then
          raise exception 'Ruta de ficha no valida';
        end if;
      end if;
    end loop;
  end loop;
end;
$$;
revoke all on function public.validate_automation_graph(jsonb,boolean) from public,anon,authenticated;
