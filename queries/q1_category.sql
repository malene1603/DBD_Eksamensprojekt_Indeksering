-- Henter id, navn og pris på alle produkter i den valgte kategori.
-- Tabellen og kategorien vælges via parametrene :tbl og :category_id.
select id, name, price
from :tbl
where category_id = :category_id;