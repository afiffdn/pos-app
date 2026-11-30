begin;
insert into auth.users values ('00000000-0000-0000-0000-00000000000a');
select test.login('00000000-0000-0000-0000-00000000000a');
insert into businesses(id,name) values ('1a000000-0000-0000-0000-000000000000','Toko A');
insert into products(id,business_id,name,price) values ('3a000000-0000-0000-0000-000000000000','1a000000-0000-0000-0000-000000000000','Gula',15000);
select claim_device('1a000000-0000-0000-0000-000000000000','d1000000-0000-0000-0000-000000000000','HP 1');
insert into sales(id,business_id,device_id,receipt_no,sold_at,subtotal,total)
 values ('5a000000-0000-0000-0000-000000000000','1a000000-0000-0000-0000-000000000000','d1000000-0000-0000-0000-000000000000','n-1',now(),15000,15000);
insert into stock_movements(business_id,product_id,qty,reason,sale_id)
 values ('1a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000',-1,'jual','5a000000-0000-0000-0000-000000000000');

-- nomor nota kembar (HP dipasang ulang) tidak boleh menghilangkan penjualan
insert into sales(business_id,device_id,receipt_no,sold_at,subtotal,total)
 values ('1a000000-0000-0000-0000-000000000000','d1000000-0000-0000-0000-000000000000','n-1',now(),1,1);

-- stok dikembalikan server, tepat satu kali
update sales set voided_at = now(), void_reason = 'salah' where id = '5a000000-0000-0000-0000-000000000000';
do $$ begin assert (select qty from stock_balances) = 0, 'stok tidak kembali saat batal'; end $$;
select test.fails($q$ insert into stock_movements(business_id,product_id,qty,reason,sale_id) values ('1a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000',1,'batal','5a000000-0000-0000-0000-000000000000') $q$);
-- baris jual yang terlambat sampai setelah pembatalan juga dibalik
insert into stock_movements(business_id,product_id,qty,reason,sale_id)
 values ('1a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000',-2,'jual','5a000000-0000-0000-0000-000000000000');
do $$ begin assert (select qty from stock_balances) = 0, 'jual terlambat tidak dibalik'; end $$;
insert into stock_movements select * from stock_movements where reason='jual' on conflict (id) do update set qty = excluded.qty;
do $$ begin assert (select count(*) from stock_movements) = 4; end $$;
select test.fails($q$ insert into stock_movements(business_id,product_id,qty,reason,sale_id) values ('1a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000',1,'jual','5a000000-0000-0000-0000-000000000000') $q$);
select test.fails($q$ insert into stock_movements(business_id,product_id,qty,reason) values ('1a000000-0000-0000-0000-000000000000','3a000000-0000-0000-0000-000000000000',-1,'jual') $q$);

-- penolakan memakai kode integritas, supaya antrean sinkron tidak mengulang selamanya
do $$ begin
  update sales set voided_at = null, void_reason = null where id = '5a000000-0000-0000-0000-000000000000';
  raise exception 'seharusnya ditolak';
exception when check_violation then null;
end $$;
rollback;
