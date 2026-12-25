-- S3: Composite index, med pris først
create index :"ix" on :tbl (price, category_id);