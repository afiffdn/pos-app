begin;
insert into auth.users values
 ('00000000-0000-0000-0000-00000000000a'),('00000000-0000-0000-0000-00000000000b');

select test.login('00000000-0000-0000-0000-00000000000a');
insert into businesses(id,name) values ('1a000000-0000-0000-0000-000000000000','Toko A');
insert into units(id,business_id,name) values ('2a000000-0000-0000-0000-000000000000','1a000000-0000-0000-0000-000000000000','pcs');
insert into products(id,business_id,unit_id,name,price,barcode)
 values ('3a000000-0000-0000-0000-000000000000','1a000000-0000-0000-0000-000000000000','2a000000-0000-0000-0000-000000000000','Kopi',15000,'899');
select test.fails($q$ insert into products(business_id,name,price,barcode) values ('1a000000-0000-0000-0000-000000000000','Teh',5000,'899') $q$);
select test.fails($q$ insert into products(business_id,name,price,type) values ('1a000000-0000-0000-0000-000000000000','Tenda',5000,'sewa') $q$);
select test.fails($q$ insert into products(business_id,name,price) values ('1a000000-0000-0000-0000-000000000000','Minus',-1) $q$);
select test.fails($q$ delete from products $q$);

select test.login('00000000-0000-0000-0000-00000000000b');
insert into businesses(id,name) values ('1b000000-0000-0000-0000-000000000000','Toko B');
-- barcode sama boleh di usaha lain
insert into products(business_id,name,price,barcode) values ('1b000000-0000-0000-0000-000000000000','Roti',8000,'899');
select test.fails($q$ insert into products(business_id,name,price) values ('1a000000-0000-0000-0000-000000000000','Susup',1) $q$);
select test.fails($q$ insert into products(business_id,unit_id,name,price) values ('1b000000-0000-0000-0000-000000000000','2a000000-0000-0000-0000-000000000000','x',1) $q$);
select test.fails($q$ insert into product_variants(business_id,product_id,name,price) values ('1b000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000','x',1) $q$);
do $$ begin assert (select count(*) from products)=1, 'B melihat produk A'; end $$;
rollback;
