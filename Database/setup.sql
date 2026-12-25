\set ON_ERROR_STOP on
     
drop schema if exists marketplace cascade;
create schema marketplace;

create table marketplace.categories (
    id integer primary key,
    name text not null 
);

create table marketplace.products (
    id bigint generated always as identity primary key,
    category_id integer not null references marketplace.categories (id),
    name text not null,
    description text not null,
    price numeric(10,2) not null,
    created_at timestamptz not null 
);

create table marketplace.products_uniform (like marketplace.products including all);

insert into marketplace.categories (id, name)
select g, 'Kategori ' || g from generate_series(1, 101) as g;

select setseed(0.42);
insert into marketplace.products (category_id, name, description, price, created_at)
select 
    case 
        when i % 10000 = 0 then 101
        when r < 0.45 then 1
        when r < 0.60 then 2
        when r < 0.70 then 3
        when r < 0.78 then 4
        else 5 + floor(random() * 96)::int
    end,
    'Produkt ' || i,
    md5(i::text) || md5((i * 7)::text),
    round((1 + random() * 999)::numeric, 2),
    timestamptz '2026-12-01 00:00:00+00' - random() * interval '365 days'
from (select i, random() as r from generate_series(1,1000000) as i) as s;
       
insert into marketplace.products_uniform (category_id, name, description, price, created_at)
select
    1 + (i % 101),
    'Produkt ' || i,
    md5(i::text) || md5((i * 7)::text),
    round((1 + random() * 999)::numeric, 2),
    timestamptz '2026-12-01 00:00:00+00' - random() * interval '365 days'
from generate_series(1, 1000000) as i;

VACUUM ANALYZE marketplace.products;
VACUUM ANALYZE marketplace.products_uniform;