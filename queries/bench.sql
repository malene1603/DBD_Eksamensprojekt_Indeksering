-- Henter en forespørgsels execution plan som JSON.
-- ANALYZE og BUFFERS gør det muligt at måle både tid og forbrug af ressourcer.
create function pg_temp.plan_json(q text) returns jsonb
language plpgsql as $$
declare
    result json;
begin
    execute 'explain (analyze, buffers, format json) ' || q into result;
    return result::jsonb;
end $$;

-- Udfører benchmarks for de tre forespørgsler på to kategorier.
-- Returnerer median, min. og maks. tid samt oplysninger fra execution plan.
create function pg_temp.bench(tbl text)
returns table (
  query text,
  category int,
  median_ms numeric,
  min_ms numeric,
  max_ms numeric,
  scan text,
  est_rows bigint,
  actual_rows bigint,
  buffers bigint
)
language plpgsql as $$
declare
    q record;
    c int;
    sql text;
    p jsonb;
    times numeric[];
    scan_node jsonb;
    i int;
begin
    -- De tre forespørgsler, der bruges i projektet.
    for q in
        select * from (values
               ('q1_category', 'select id, name, price from %s where category_id = %s'),
               ('q2_top20', 'select id, name, price from %s where category_id = %s order by price limit 20'),
               ('q3_price_range', 'select id, name, price from %s where category_id = %s and price between 100 and 150')
          ) as v(name, template)
    loop
        -- Tester både den populære og den sjældne kategori.
        foreach c in array array[1, 101] loop
            sql := format(q.template, tbl, c);

            -- Første kørsel bruges som opvarmning og gemmes ikke.
            perform pg_temp.plan_json(sql);

            times := '{}';

            -- Udfører fem målinger af hver forespørgsel.
            for i in 1..5 loop
                p := pg_temp.plan_json(sql);
                times := times || (p -> 0 ->> 'Execution Time')::numeric;
            end loop;

            -- Finder den scanningstype, der bruges i execution plan.
            scan_node := jsonb_path_query_first(
                p,
                '$.** ? (@."Node Type" like_regex "Scan$")'
            );

            query := q.name;
            category := c;

            -- Beregner medianen samt den hurtigste og langsomste kørsel.
            median_ms := (
                select percentile_cont(0.5) within group (order by t)
                from unnest(times) as t
            );

            min_ms := (select min(t) from unnest(times) as t);
            max_ms := (select max(t) from unnest(times) as t);

            -- Henter scanningstype og PostgreSQLs estimat
            -- sammenlignet med det faktiske antal rækker.
            scan := scan_node ->> 'Node Type';
            est_rows := (scan_node ->> 'Plan Rows')::bigint;
            actual_rows := (scan_node ->> 'Actual Rows')::bigint;

            -- Lægger cachede og læste blokke sammen.
            -- Hver buffer svarer til en side på 8 KB.
            buffers :=
                coalesce((p -> 0 -> 'Plan' ->> 'Shared Hit Blocks')::bigint, 0)
                + coalesce((p -> 0 -> 'Plan' ->> 'Shared Read Blocks')::bigint, 0);

            return next;
        end loop;
    end loop;
end $$;

-- Kører benchmarken for den valgte tabel og viser resultaterne.
select query, category,
       round(median_ms, 2) as median_ms,
       round(min_ms, 2) as min_ms,
       round(max_ms, 2) as max_ms,
       scan, est_rows, actual_rows, buffers
from pg_temp.bench(:'tbl');
