-- Viser de fem kategorier med flest produkter og deres andel af alle produkter.
select category_id,
       count(*) as antal,
       round(100.0 * count(*) / sum(count(*)) over (), 1) as procent
from marketplace.products
group by category_id
order by antal desc
limit 5;

-- Tjekker hvor mange produkter der er i den sjældne kategori 101.
select category_id, count(*) as antal
from marketplace.products
where category_id = 101
group by  category_id;

-- Viser PostgreSQLs statistik for category_id.
-- Her ses blandt andet, hvor mange forskellige kategorier der er,
-- og hvilke kategorier PostgreSQL vurderer er mest almindelige.
select n_distinct,
       (most_common_vals::text::int[])[1:5] as mest_almindelige_kategorier,
       (most_common_freqs::text::float8[])[1:5] as deres_andele
from pg_stats
where schemaname = 'marketplace' and tablename = 'products' and attname = 'category_id';

-- Undersøger om kategori 101 er blandt PostgreSQLs fem mest almindelige kategorier.
-- Hvis resultatet er NULL, er den ikke med på listen.
select array_position(most_common_vals::text::int[], 101) as plads_for_101
from pg_stats
where schemaname = 'marketplace' and tablename = 'products' and attname = 'category_id';
