CREATE OR REPLACE FUNCTION public.reality_continuity_canonical_json_v1(p jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare result text;
begin
 if p is null or jsonb_typeof(p)='null' then return 'null';end if;
 if jsonb_typeof(p)='object' then
  select '{'||coalesce(string_agg(to_jsonb(k)::text||':'||
   public.reality_continuity_canonical_json_v1(v),',' order by k),'')||'}'
  into result from jsonb_each(p) as pairs(k,v);
  return result;
 elsif jsonb_typeof(p)='array' then
  select '['||coalesce(string_agg(public.reality_continuity_canonical_json_v1(v),',' order by seq),'')||']'
  into result from jsonb_array_elements(p) with ordinality as items(v,seq);
  return result;
 end if;
 return p::text;
end $function$
;
