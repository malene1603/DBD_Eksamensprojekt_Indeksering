select category_id,
       count(*) as antal,
       round(100.0 * count(*) / sum(count(*)) over (), 1) as procent
from marketplace.products
group by category_id
order by antal desc
limit 5;

select category_id, count(*) as antal
from marketplace.products
where category_id = 101
group by  category_id;

select n_distinct,
       (most_common_vals::text::int[])[1:5] as mest_almindelige_kategorier,
       (most_common_freqs::text::float8[])[1:5] as deres_andele
from pg_stats
where schemaname = 'marketplace' and tablename = 'products' and attname = 'category_id';

select array_position(most_common_vals::text::int[], 101) as plads_for_101
from pg_stats
where schemaname = 'marketplace' and tablename = 'products' and attname = 'category_id';
