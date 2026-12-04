-- Agenda source per tenant. The configuration only references tenant API
-- resources and field names; credentials stay in tenant_api_integrations.
create table if not exists public.tenant_agenda_settings (
  tenant_id uuid primary key references public.tenants(id) on delete cascade,
  source_kind text not null default 'none'
    check (source_kind in ('none', 'api', 'outlook', 'google')),
  config jsonb not null default '{}'::jsonb
    check (jsonb_typeof(config) = 'object' and pg_column_size(config) <= 16384),
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);

alter table public.tenant_agenda_settings enable row level security;

revoke all on public.tenant_agenda_settings from public, anon, authenticated;
grant select on public.tenant_agenda_settings to authenticated;
grant all on public.tenant_agenda_settings to service_role;

drop policy if exists "active tenant members can view agenda settings"
  on public.tenant_agenda_settings;
create policy "active tenant members can view agenda settings"
  on public.tenant_agenda_settings for select to authenticated
  using (public.current_tenant_role(tenant_id) is not null);
