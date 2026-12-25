-- S2: Composite index, med kategori først.
create index :"ix" on :tbl (category_id, price);