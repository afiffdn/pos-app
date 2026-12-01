begin;
insert into auth.users values ('00000000-0000-0000-0000-00000000000a');
select test.login('00000000-0000-0000-0000-00000000000a');
insert into businesses(id,name) values ('1a000000-0000-0000-0000-000000000000','Toko A');
insert into products(id,business_id,name,price) values ('3a000000-0000-0000-0000-000000000000','1a000000-0000-0000-0000-000000000000','Roti',8000);
update products set photo_path = '1a000000-0000-0000-0000-000000000000/3a000000-0000-0000-0000-000000000000.jpg';
update products set photo_path = null;
-- tidak boleh menunjuk berkas milik usaha lain
select test.fails($q$ update products set photo_path = '1b000000-0000-0000-0000-000000000000/x.jpg' $q$);
rollback;
