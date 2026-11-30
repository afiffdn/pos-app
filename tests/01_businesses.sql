begin;
insert into auth.users values
 ('00000000-0000-0000-0000-00000000000a'),('00000000-0000-0000-0000-00000000000b');
select test.login('00000000-0000-0000-0000-00000000000a');
insert into businesses(id,name) values ('10000000-0000-0000-0000-000000000001','Toko A');
do $$ begin assert (select count(*) from businesses)=1; end $$;
select test.fails($q$ delete from businesses $q$);
select test.fails($q$ truncate businesses $q$);
select test.fails($q$ update businesses set tax_rate = 101 $q$);
select test.login('00000000-0000-0000-0000-00000000000b');
do $$ begin assert (select count(*) from businesses)=0, 'B melihat usaha A'; end $$;
select test.fails($q$ insert into businesses(name,owner_id)
 values ('x','00000000-0000-0000-0000-00000000000a') $q$);
rollback;
