select id, name, price
from :tbl
where category_id = :category_id
and price between 100 and 150;