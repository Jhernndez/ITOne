alter table public.whatsapp_messages
  add column interactive_reply_id text
    check (interactive_reply_id is null or length(interactive_reply_id) between 1 and 256);

alter function public.ingest_whatsapp_messages(uuid,jsonb) rename to ingest_whatsapp_messages_before_buttons;
revoke all on function public.ingest_whatsapp_messages_before_buttons(uuid,jsonb) from public,anon,authenticated,service_role;

create function public.ingest_whatsapp_messages(p_account_id uuid,p_messages jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare result jsonb; item jsonb;
begin
  result := ingest_whatsapp_messages_before_buttons(p_account_id,p_messages);
  -- Keep the reply identity and its queued bot job in the same transaction.
  for item in select value from jsonb_array_elements(p_messages) loop
    if item->>'interactive_reply_id' is not null then
      update whatsapp_messages set interactive_reply_id=item->>'interactive_reply_id'
        where whatsapp_account_id=p_account_id and provider_message_id=item->>'provider_message_id'
          and direction='inbound' and message_type='interactive' and original_message_id is null;
    end if;
  end loop;
  return result;
end;
$$;
revoke all on function public.ingest_whatsapp_messages(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.ingest_whatsapp_messages(uuid,jsonb) to service_role;
