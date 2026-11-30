begin;
insert into auth.users values
 ('00000000-0000-0000-0000-00000000000a'),('00000000-0000-0000-0000-00000000000b');
select test.login('00000000-0000-0000-0000-00000000000a');
insert into businesses(id,name) values ('1a000000-0000-0000-0000-000000000000','Toko A');
select claim_device('1a000000-0000-0000-0000-000000000000','d1000000-0000-0000-0000-000000000000','HP 1');
select claim_device('1a000000-0000-0000-0000-000000000000','d2000000-0000-0000-0000-000000000000','HP 2');
do $$ begin
  assert (select active_device_id from businesses where id='1a000000-0000-0000-0000-000000000000')='d2000000-0000-0000-0000-000000000000';
  assert (select count(*) from devices)=2;
end $$;
-- satu HP boleh memegang beberapa usaha
insert into businesses(id,name) values ('1c000000-0000-0000-0000-000000000000','Toko C');
select claim_device('1c000000-0000-0000-0000-000000000000','d2000000-0000-0000-0000-000000000000','HP 2');
do $$ begin assert (select count(*) from devices where device_id='d2000000-0000-0000-0000-000000000000')=2; end $$;
insert into employees(business_id,name,pin_hash,pin_salt) values ('1a000000-0000-0000-0000-000000000000','Sari','h','s');
select test.fails($q$ insert into employees(business_id,name,pin_salt) values ('1a000000-0000-0000-0000-000000000000','Budi','s') $q$);
select test.fails($q$ delete from employees $q$);

select test.login('00000000-0000-0000-0000-00000000000b');
select test.fails($q$ select claim_device('1a000000-0000-0000-0000-000000000000','d3000000-0000-0000-0000-000000000000','x') $q$);
do $$ begin
  assert (select count(*) from employees)=0;
  assert (select count(*) from devices)=0;
end $$;
rollback;
