select id, name, price
from :tbl
where category_id = :category_id
order by price
limit 20;