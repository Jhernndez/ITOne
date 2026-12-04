-- API blocks can derive "si"/"no" from a list holding exactly one record (match_variable).
alter function public.validate_automation_graph(jsonb,boolean) rename to validate_automation_graph_before_api_match;
revoke all on function public.validate_automation_graph_before_api_match(jsonb,boolean)
  from public,anon,authenticated,service_role;
create function public.validate_automation_graph(p_graph jsonb,p_publish boolean)
returns void language plpgsql set search_path=public as $$
declare n jsonb; variable text; path text; outputs jsonb;
begin
  perform validate_automation_graph_before_api_match(p_graph,p_publish);
  if not p_publish then return; end if;
  for n in select value from jsonb_array_elements(p_graph->'nodes') loop
    variable := trim(coalesce(n->'config'->>'match_variable',''));
    if variable = '' then continue; end if;
    path := coalesce(nullif(trim(n->'config'->>'match_path'),''),'body');
    outputs := nullif(trim(coalesce(n->'config'->>'output_map','')),'')::jsonb;
    if n->>'kind' <> 'api'
      or variable !~ '^[a-zA-Z][a-zA-Z0-9_]{0,39}$'
      or path !~ '^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z0-9_]+)*$'
      or exists(select 1 from unnest(string_to_array(path,'.')) part
        where part in ('__proto__','prototype','constructor'))
      or variable = coalesce(nullif(trim(n->'config'->>'result_variable'),''),'api_result')
      or coalesce(outputs ? variable,false) then
      raise exception 'Resultado derivado de la API no valido';
    end if;
  end loop;
end;
$$;
revoke all on function public.validate_automation_graph(jsonb,boolean) from public,anon,authenticated;
