-- Måler hvor lang tid det tager at indsætte 100.000 produkter.
-- Indsættelsen rulles tilbage bagefter, så tabellen ikke ændres.
create function pg_temp.insert_ms() returns numeric
language plpgsql as $$
declare
    started timestamptz;
    ms numeric;
begin
    begin
        -- Starter tidtagningen og indsætter de nye produkter.
        started := clock_timestamp();
        insert into marketplace.products (category_id, name, description, price, created_at)
        select 1 + (i % 101),
               'Nyt produkt ' || i,
               md5(i::text) || md5((i * 7)::text),
               round((1 + random() * 999)::numeric, 2),
               now()
        from generate_series(1, 100000) as i;

        -- Beregner tiden for indsættelsen i millisekunder.
        ms := extract(epoch from clock_timestamp() - started) * 1000;
           
        -- Ruller indsættelsen tilbage efter målingen.
        raise exception 'rulles tilbage';
    exception when raise_exception then null;
    end;
    return ms;
end $$;

-- Udfører indsættelsestesten fem gange og beregner median, minimum og maksimum.
select round(percentile_cont(0.5) within group (order by ms)::numeric, 0) as median_ms,
       round(min(ms), 0) as min_ms,
       round(max(ms), 0) as max_ms
from (select pg_temp.insert_ms() as ms from generate_series(1, 5)) as runs;