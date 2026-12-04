grant insert (tenant_id, name, base_url, auth_type, auth_config, enabled, updated_at),
  update (tenant_id, name, base_url, auth_type, auth_config, enabled, updated_at)
  on public.tenant_api_integrations to service_role;
