begin;
insert into auth.users values
 ('00000000-0000-0000-0000-00000000000a'),('00000000-0000-0000-0000-00000000000b');
select test.login('00000000-0000-0000-0000-00000000000a');
insert into businesses(id,name) values ('1a000000-0000-0000-0000-000000000000','Toko A');
insert into products(id,business_id,name,price) values ('3a000000-0000-0000-0000-000000000000','1a000000-0000-0000-0000-000000000000','Gula',15000);
select claim_device('1a000000-0000-0000-0000-000000000000','d1000000-0000-0000-0000-000000000000','HP 1');
insert into sales(id,business_id,device_id,receipt_no,sold_at,subtotal,total)
 select id::uuid,'1a000000-0000-0000-0000-000000000000','d1000000-0000-0000-0000-000000000000',n,now(),1,1
 from (values ('5a000000-0000-0000-0000-000000000000','n-1'),('5b000000-0000-0000-0000-000000000000','n-2')) v(id,n);
insert into stock_movements(business_id,product_id,qty,reason,sale_id)
 select '1a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000',q,r,s::uuid
 from (values (1,'masuk',null),(-1,'jual','5a000000-0000-0000-0000-000000000000'),(-1,'jual','5b000000-0000-0000-0000-000000000000')) v(q,r,s);
-- dua penjualan offline atas stok yang sama: diterima, saldo negatif
do $$ begin assert (select qty from stock_balances) = -1; end $$;
update sales set voided_at = now(), void_reason = 'salah' where id = '5a000000-0000-0000-0000-000000000000';
do $$ begin assert (select qty from stock_balances) = 0; end $$;
select test.fails($q$ insert into stock_movements(business_id,product_id,qty,reason) values ('1a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000',0,'masuk') $q$);
select test.fails($q$ insert into stock_movements(business_id,product_id,qty,reason) values ('1a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000',1,'lain') $q$);
select test.fails($q$ update stock_movements set qty = 99 $q$);
select test.fails($q$ delete from stock_movements $q$);
insert into stock_movements select * from stock_movements on conflict (id) do update set qty = excluded.qty;
do $$ begin assert (select count(*) from stock_movements) = 4; end $$;
select test.login('00000000-0000-0000-0000-00000000000b');
do $$ begin assert (select count(*) from stock_balances) = 0, 'B melihat stok A'; end $$;
rollback;
