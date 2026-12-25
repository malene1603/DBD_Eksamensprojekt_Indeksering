
create function pg_temp.plan_json(q text) returns jsonb
language plpgsql as $$
declare
    result json;
begin
    execute 'explain (analyze, buffers, format json) ' || q into result;
    return result::jsonb;
end $$;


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
    for q in
        select * from (values
               ('q1_category', 'select id, name, price from %s where category_id = %s'),
               ('q2_top20', 'select id, name, price from %s where category_id = %s order by price limit 20'),
               ('q3_price_range', 'select id, name, price from %s where category_id = %s and price between 100 and 150')
          ) as v(name, template)
    loop
        foreach c in array array[1, 101] loop
            sql := format(q.template, tbl, c);

            perform pg_temp.plan_json(sql);

            times := '{}';

            for i in 1..5 loop
                p := pg_temp.plan_json(sql);
                times := times || (p -> 0 ->> 'Execution Time')::numeric;
            end loop;

            scan_node := jsonb_path_query_first(
                p,
                '$.** ? (@."Node Type" like_regex "Scan$")'
            );

            query := q.name;
            category := c;

            median_ms := (
                select percentile_cont(0.5) within group (order by t)
                from unnest(times) as t
            );

            min_ms := (select min(t) from unnest(times) as t);
            max_ms := (select max(t) from unnest(times) as t);

            scan := scan_node ->> 'Node Type';
            est_rows := (scan_node ->> 'Plan Rows')::bigint;
            actual_rows := (scan_node ->> 'Actual Rows')::bigint;

            buffers :=
                coalesce((p -> 0 -> 'Plan' ->> 'Shared Hit Blocks')::bigint, 0)
                + coalesce((p -> 0 -> 'Plan' ->> 'Shared Read Blocks')::bigint, 0);

            return next;
        end loop;
    end loop;
end $$;


select query, category,
       round(median_ms, 2) as median_ms,
       round(min_ms, 2) as min_ms,
       round(max_ms, 2) as max_ms,
       scan, est_rows, actual_rows, buffers
from pg_temp.bench(:'tbl');
