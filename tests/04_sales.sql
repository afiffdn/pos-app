begin;
insert into auth.users values ('00000000-0000-0000-0000-00000000000a');
select test.login('00000000-0000-0000-0000-00000000000a');
insert into businesses(id,name) values ('1a000000-0000-0000-0000-000000000000','Toko A');
insert into products(id,business_id,name,price) values ('3a000000-0000-0000-0000-000000000000','1a000000-0000-0000-0000-000000000000','Gula',15000);
select claim_device('1a000000-0000-0000-0000-000000000000','d1000000-0000-0000-0000-000000000000','HP 1');

insert into sales(id,business_id,device_id,receipt_no,sold_at,subtotal,total)
 values ('5a000000-0000-0000-0000-000000000000','1a000000-0000-0000-0000-000000000000','d1000000-0000-0000-0000-000000000000','d100-261130-0001',now(),7500,7500);
insert into sale_items(business_id,sale_id,product_id,name,qty,unit_price,unit_cost,line_total)
 values ('1a000000-0000-0000-0000-000000000000','5a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000','Gula',0.5,15000,12000,7500);
insert into payments(business_id,sale_id,method,amount,received,change,confirmed_at)
 values ('1a000000-0000-0000-0000-000000000000','5a000000-0000-0000-0000-000000000000','tunai',7500,10000,2500,now());

-- kirim ulang identik (upsert) tidak error dan tidak dobel
insert into sales select * from sales on conflict (id) do update set total = excluded.total;
insert into sale_items select * from sale_items on conflict (id) do update set qty = excluded.qty;
insert into payments select * from payments on conflict (id) do update set amount = excluded.amount;
do $$ begin assert (select count(*) from sales)=1 and (select count(*) from sale_items)=1 and (select count(*) from payments)=1; end $$;

select test.fails($q$ update sales set total = 1 $q$);
select test.fails($q$ update sale_items set qty = 2 $q$);
select test.fails($q$ update payments set amount = 1 $q$);
select test.fails($q$ delete from sales $q$);
select test.fails($q$ delete from sale_items $q$);
select test.fails($q$ delete from payments $q$);
select test.fails($q$ insert into payments(business_id,sale_id,method,amount) values ('1a000000-0000-0000-0000-000000000000','5a000000-0000-0000-0000-000000000000','kartu',1) $q$);
select test.fails($q$ insert into sale_items(business_id,sale_id,product_id,name,qty,unit_price,unit_cost,line_total) values ('1a000000-0000-0000-0000-000000000000','5a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000','x',0,15000,0,0) $q$);
select test.fails($q$ insert into sale_items(business_id,sale_id,product_id,name,qty,unit_price,unit_cost,line_total) values ('1a000000-0000-0000-0000-000000000000','5a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000','x',1,15000,0,14000) $q$);

-- produk terjual hanya diarsipkan
update products set archived_at = now();
do $$ begin assert (select count(*) from sale_items)=1; end $$;

-- batal wajib beralasan dan tidak bisa dibalik
select test.fails($q$ update sales set voided_at = now() $q$);
update sales set voided_at = now(), void_reason = 'salah input';
select test.fails($q$ update sales set voided_at = null, void_reason = null $q$);

-- antrean HP lama tetap diterima setelah diambil alih
select claim_device('1a000000-0000-0000-0000-000000000000','d2000000-0000-0000-0000-000000000000','HP 2');
insert into sales(business_id,device_id,receipt_no,sold_at,subtotal,total)
 values ('1a000000-0000-0000-0000-000000000000','d1000000-0000-0000-0000-000000000000','d100-261130-0002',now(),1000,1000);
do $$ begin assert (select count(*) from sales)=2; end $$;
rollback;
