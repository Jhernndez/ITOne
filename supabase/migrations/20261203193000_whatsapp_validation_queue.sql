alter table public.whatsapp_bot_sessions add column review_requested_at timestamptz;
update public.whatsapp_bot_sessions set review_requested_at=updated_at
  where status='human' and review_pending;

create function public.track_whatsapp_validation_time()
returns trigger language plpgsql set search_path=public as $$
begin
  if new.status='human' and new.review_pending then
    if tg_op='INSERT' then
      new.review_requested_at := now();
    elsif old.status is distinct from 'human' or not old.review_pending
      or old.node_id is distinct from new.node_id
      or old.flow_id is distinct from new.flow_id or old.version is distinct from new.version then
      new.review_requested_at := now();
    else
      new.review_requested_at := old.review_requested_at;
    end if;
  else
    new.review_requested_at := null;
  end if;
  return new;
end;
$$;
revoke all on function public.track_whatsapp_validation_time() from public,anon,authenticated,service_role;
create trigger track_whatsapp_validation_time before insert or update on public.whatsapp_bot_sessions
  for each row execute function public.track_whatsapp_validation_time();

create index whatsapp_pending_validations_idx
  on public.whatsapp_bot_sessions(tenant_id,review_requested_at,conversation_id)
  where status='human' and review_pending;

create function public.list_whatsapp_validations(
  p_tenant_id uuid,p_limit integer default 20,p_offset integer default 0
) returns jsonb language plpgsql stable security definer set search_path=public as $$
declare result jsonb;
begin
  if public.current_tenant_role(p_tenant_id) is null then
    raise exception 'No tienes acceso a esta empresa';
  end if;
  if p_limit is null or p_limit not between 1 and 100 or p_offset is null or p_offset<0 then
    raise exception 'Paginacion no valida';
  end if;
  with pending as materialized (
    select s.conversation_id,s.account_id,s.flow_id,s.updated_at,s.review_requested_at,c.contact_id
    from whatsapp_bot_sessions s
    join whatsapp_conversations c on c.id=s.conversation_id and c.tenant_id=s.tenant_id
      and c.whatsapp_account_id=s.account_id
    where s.tenant_id=p_tenant_id and s.status='human' and s.review_pending
      and public.can_access_whatsapp_number(p_tenant_id,s.account_id)
  ), page as (
    select * from pending order by review_requested_at,conversation_id limit p_limit offset p_offset
  )
  select jsonb_build_object(
    'total',(select count(*) from pending),
    'items',coalesce((
      select jsonb_agg(jsonb_build_object(
        'conversation_id',s.conversation_id,'account_id',s.account_id,
        'requested_at',s.review_requested_at,'updated_at',s.updated_at,
        'name',coalesce(nullif(p.fields->'name'->>'value',''),nullif(contact.display_name,''),
          nullif(contact.profile_name,''),contact.phone_number,contact.whatsapp_user_id,'Paciente'),
        'phone',coalesce(contact.phone_number,contact.whatsapp_user_id,''),
        'account_name',coalesce(a.name,a.display_phone_number,'WhatsApp'),
        'account_phone',a.display_phone_number,'flow_name',f.name,
        'patient_fields',coalesce(p.fields,'{}'::jsonb),
        'preview',left(latest.body,500)
      ) order by s.review_requested_at,s.conversation_id)
      from page s
      join whatsapp_accounts a on a.id=s.account_id and a.tenant_id=p_tenant_id
      join whatsapp_contacts contact on contact.id=s.contact_id and contact.tenant_id=p_tenant_id
      left join whatsapp_patient_profiles p on p.tenant_id=p_tenant_id
        and p.account_id=s.account_id and p.contact_id=s.contact_id
      left join automation_flows f on f.id=s.flow_id and f.tenant_id=p_tenant_id
      left join lateral (
        select m.body from whatsapp_messages m
        where m.tenant_id=p_tenant_id and m.conversation_id=s.conversation_id
          and m.whatsapp_account_id=s.account_id and m.original_message_id is null
        order by m.created_at desc,m.id desc limit 1
      ) latest on true
    ),'[]'::jsonb)
  ) into result;
  return result;
end;
$$;
revoke all on function public.list_whatsapp_validations(uuid,integer,integer) from public,anon;
grant execute on function public.list_whatsapp_validations(uuid,integer,integer) to authenticated;

create function public.resolve_whatsapp_validation(
  p_tenant_id uuid,p_conversation_id uuid,p_expected_updated_at timestamptz,
  p_action text,p_reason text default ''
) returns void language plpgsql security definer set search_path=public as $$
declare c whatsapp_conversations; s whatsapp_bot_sessions;
begin
  select * into c from whatsapp_conversations
    where id=p_conversation_id and tenant_id=p_tenant_id for update;
  if c.id is null or not public.can_access_whatsapp_number(p_tenant_id,c.whatsapp_account_id) then
    raise exception 'No tienes acceso a esta conversacion';
  end if;
  if p_action is null or p_action not in ('approve','deny') then
    raise exception 'Decision no valida';
  end if;
  select * into s from whatsapp_bot_sessions where conversation_id=c.id for update;
  if s.conversation_id is null or s.status is distinct from 'human' or not s.review_pending
    or p_expected_updated_at is null or s.updated_at is distinct from p_expected_updated_at then
    raise exception 'La validacion cambio o ya fue resuelta. Actualiza la lista';
  end if;
  perform public.control_whatsapp_bot(p_tenant_id,p_conversation_id,p_action,p_reason);
end;
$$;
revoke all on function public.resolve_whatsapp_validation(uuid,uuid,timestamptz,text,text) from public,anon;
grant execute on function public.resolve_whatsapp_validation(uuid,uuid,timestamptz,text,text) to authenticated;
