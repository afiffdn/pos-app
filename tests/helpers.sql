create schema test;
grant usage on schema test to authenticated;

create function test.login(u uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', u::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

-- Lulus hanya bila perintah ditolak.
create function test.fails(cmd text) returns void language plpgsql as $$
declare berhasil boolean := false;
begin
  begin
    execute cmd;
    berhasil := true;
  exception when others then null;
  end;
  if berhasil then raise exception 'seharusnya ditolak: %', cmd; end if;
end $$;
