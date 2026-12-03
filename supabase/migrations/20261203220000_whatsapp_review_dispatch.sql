create function public.dispatch_whatsapp_review_job()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  begin
    perform public.dispatch_whatsapp_bot();
  exception when others then
    raise warning 'No se pudo despertar el worker para la revision (SQLSTATE %); cron procesara el trabajo pendiente', sqlstate;
  end;
  return new;
end;
$$;
revoke all on function public.dispatch_whatsapp_review_job() from public,anon,authenticated,service_role;

create trigger dispatch_whatsapp_review_job
  after insert on public.whatsapp_bot_jobs
  for each row when (new.message_id is null and new.status='pending')
  execute function public.dispatch_whatsapp_review_job();
