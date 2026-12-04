select cron.unschedule(jobid) from cron.job where jobname='itone-health-confirmation-review';

drop function public.review_overdue_demo_health(timestamptz);
drop function public.demo_health_confirmation_due(timestamptz,timestamptz);
drop function public.demo_health_change_allowed(timestamptz,timestamptz);
drop function public.run_demo_health(text,text,jsonb,text);
drop function public.run_demo_appointments(text,text,jsonb,text);
drop function public.install_demo_health(uuid,text,text);
drop function public.seed_demo_health(uuid);
drop function public.list_demo_agenda(uuid);
drop function public.list_demo_agenda_before_health(uuid);
drop function public.install_demo_appointments(uuid,text,text);
drop function public.install_demo_appointments_v1(uuid,text,text);
drop function public.seed_demo_agenda(uuid);

delete from public.tenant_api_integrations
  where id in (select integration_id from public.demo_appointment_integrations);

drop table public.demo_health_appointments;
drop table public.demo_health_requests;
drop table public.demo_health_slots;
drop table public.demo_appointment_patients;
drop table public.demo_appointment_slots;
drop table public.demo_appointment_effects;
drop table public.demo_appointment_integrations;
