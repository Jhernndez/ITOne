create function public.demo_health_confirmation_due(p_since timestamptz,p_now timestamptz)
returns boolean language sql stable set search_path=public as $$
  select coalesce(sum(extract(epoch from greatest(interval '0',
    least(p_now at time zone 'America/Bogota',d+interval '17 hours')-
    greatest(p_since at time zone 'America/Bogota',d+interval '7 hours')))),0)>=1800
  from generate_series(
    (p_since at time zone 'America/Bogota')::date::timestamp,
    (p_now at time zone 'America/Bogota')::date::timestamp,interval '1 day') d
  where extract(isodow from d) between 1 and 5;
$$;
revoke all on function public.demo_health_confirmation_due(timestamptz,timestamptz)
  from public,anon,authenticated,service_role;

create function public.review_overdue_demo_health(p_now timestamptz default now())
returns integer language plpgsql security definer set search_path=public as $$
declare candidate record; s whatsapp_bot_sessions; r demo_health_requests;
  graph_value jsonb; target text; since_value timestamptz; total integer := 0;
  reason constant text := 'Sin respuesta durante 30 minutos de atencion (lunes a viernes, 07:00-17:00, America/Bogota).';
begin
  for candidate in
    select c.id conversation_id,req.id request_id
    from whatsapp_conversations c
    join demo_health_requests req on req.conversation_id=c.id and req.tenant_id=c.tenant_id
    join whatsapp_bot_sessions session on session.conversation_id=c.id and session.tenant_id=c.tenant_id
    where req.status='Preagendada' and session.status='waiting'
      and session.variables #>> '{solicitud,body,solicitud_id}'=req.id::text
      and demo_health_confirmation_due(greatest(req.updated_at,session.updated_at),p_now)
    order by req.updated_at,req.id
    limit 100 for update of c skip locked
  loop
    -- Use the same conversation lock as worker claims and human controls.
    select * into s from whatsapp_bot_sessions where conversation_id=candidate.conversation_id for update;
    select * into r from demo_health_requests where id=candidate.request_id for update;
    if s.status<>'waiting' or r.status<>'Preagendada'
      or s.variables #>> '{solicitud,body,solicitud_id}' is distinct from r.id::text
      or exists(select 1 from whatsapp_bot_jobs where conversation_id=s.conversation_id
        and status in ('pending','processing'))
      or not exists(select 1 from whatsapp_bot_bindings b where b.tenant_id=s.tenant_id
        and b.account_id=s.account_id and b.flow_id=s.flow_id and b.version=s.version and b.enabled) then
      continue;
    end if;
    select greatest(r.updated_at,s.updated_at,max(m.created_at)) into since_value
      from whatsapp_messages m where m.tenant_id=s.tenant_id and m.conversation_id=s.conversation_id
        and m.direction='inbound' and m.source='cloud_api' and m.original_message_id is null;
    if not demo_health_confirmation_due(since_value,p_now) then continue; end if;
    select graph into graph_value from automation_flow_versions
      where tenant_id=s.tenant_id and flow_id=s.flow_id and version=s.version;
    select n->'config'->>'timeout_review_node' into target
      from jsonb_array_elements(graph_value->'nodes') n
      where n->>'id'=s.node_id and n->>'kind'='options'
        and n->'config'->>'inactivity_review'='business_30m';
    if target is null or not exists(select 1 from jsonb_array_elements(graph_value->'nodes') n
      where n->>'id'=target and n->>'kind'='review') then continue; end if;
    update whatsapp_bot_sessions set node_id=target,status='human',review_pending=true,
      review_requested_at=now(),error=null,updated_at=now()
      where conversation_id=s.conversation_id;
    update demo_health_requests set status='Revisión humana',
      notes=reason||E'\n'||left(coalesce(notes,''),1900),updated_at=now() where id=r.id;
    total := total+1;
  end loop;
  return total;
end;
$$;
revoke all on function public.review_overdue_demo_health(timestamptz) from public,anon,authenticated;
grant execute on function public.review_overdue_demo_health(timestamptz) to service_role;
select cron.schedule('itone-health-confirmation-review','* * * * *',
  'select public.review_overdue_demo_health();');
