-- Henter produkter i den valgte kategori med en pris mellem 100 og 150 kr.
select id, name, price
from :tbl
where category_id = :category_id
and price between 100 and 150;