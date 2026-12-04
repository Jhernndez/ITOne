-- API blocks can copy several response fields into flow variables (output_map).
alter function public.validate_automation_graph(jsonb,boolean) rename to validate_automation_graph_before_output_map;
revoke all on function public.validate_automation_graph_before_output_map(jsonb,boolean)
  from public,anon,authenticated,service_role;
create function public.validate_automation_graph(p_graph jsonb,p_publish boolean)
returns void language plpgsql set search_path=public as $$
declare n jsonb; m jsonb; k text; v jsonb;
begin
  perform validate_automation_graph_before_output_map(p_graph,p_publish);
  if not p_publish then return; end if;
  for n in select value from jsonb_array_elements(p_graph->'nodes') loop
    if coalesce(trim(n->'config'->>'output_map'),'') = '' then continue; end if;
    if n->>'kind' <> 'api' then
      raise exception 'Datos que se guardan de la API no validos';
    end if;
    begin
      m := (n->'config'->>'output_map')::jsonb;
    exception when others then
      raise exception 'Datos que se guardan de la API no validos';
    end;
    if jsonb_typeof(m) is distinct from 'object'
      or (select count(*) from jsonb_object_keys(m)) > 20 then
      raise exception 'Datos que se guardan de la API no validos';
    end if;
    for k,v in select key,value from jsonb_each(m) loop
      if k !~ '^[a-zA-Z][a-zA-Z0-9_]{0,39}$'
        or jsonb_typeof(v) is distinct from 'string'
        or v #>> '{}' !~ '^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)*$'
        or exists(select 1 from unnest(string_to_array(v #>> '{}','.')) part
          where part in ('__proto__','prototype','constructor')) then
        raise exception 'Datos que se guardan de la API no validos';
      end if;
    end loop;
  end loop;
end;
$$;
revoke all on function public.validate_automation_graph(jsonb,boolean) from public,anon,authenticated;

-- Imported OpenAPI/Swagger documentation, used only to configure blocks. Never executed.
create table public.tenant_api_documents (
  integration_id uuid primary key references public.tenant_api_integrations(id) on delete cascade,
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  source text not null check (length(source) between 1 and 2048),
  document jsonb not null check (
    jsonb_typeof(document) = 'object' and octet_length(document::text) <= 2000000
  ),
  updated_at timestamptz not null default now()
);
create index tenant_api_documents_tenant_idx on public.tenant_api_documents (tenant_id);
alter table public.tenant_api_documents enable row level security;
revoke all on public.tenant_api_documents from public, anon, authenticated;
grant select, insert, update, delete on public.tenant_api_documents to authenticated;
create policy "active tenant members can view api documents"
  on public.tenant_api_documents for select to authenticated
  using (public.current_tenant_role(tenant_id) is not null);
create policy "active tenant admins can manage api documents"
  on public.tenant_api_documents for all to authenticated
  using (public.current_tenant_role(tenant_id) = 'tenant_admin')
  with check (
    public.current_tenant_role(tenant_id) = 'tenant_admin'
    and exists (
      select 1 from public.tenant_api_integrations integration
      where integration.id = tenant_api_documents.integration_id
        and integration.tenant_id = tenant_api_documents.tenant_id
    )
  );
