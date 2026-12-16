-- SAMASTA AWARD — Top of Member
-- Cara pakai: Supabase > SQL Editor > tempel semua > GANTI PASSWORD di bawah > Run.

create extension if not exists pgcrypto with schema extensions;

create table if not exists sa_settings (
  id int primary key default 1 check (id = 1),
  title text not null default 'Top of Member',
  deadline timestamptz not null default now() + interval '7 days',
  voting_open boolean not null default true,
  show_results boolean not null default true,
  nom_token text not null default replace(gen_random_uuid()::text,'-',''),
  pass_hash text not null
);
create table if not exists sa_units (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now()
);
create table if not exists sa_candidates (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  unit_id uuid not null references sa_units(id) on delete cascade,
  photo text not null default '',
  created_at timestamptz not null default now()
);
create table if not exists sa_voters (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text not null unique,
  created_at timestamptz not null default now()
);
-- Pilihan disimpan per anggota (1 suara), tetapi tidak pernah dikirim ke halaman mana pun.
create table if not exists sa_votes (
  voter_id uuid primary key references sa_voters(id) on delete cascade,
  candidate_id uuid not null references sa_candidates(id) on delete cascade,
  created_at timestamptz not null default now()
);

-- Tabel dikunci total; akses hanya lewat fungsi di bawah.
alter table sa_settings enable row level security;
alter table sa_units enable row level security;
alter table sa_candidates enable row level security;
alter table sa_voters enable row level security;
alter table sa_votes enable row level security;

insert into sa_settings (id, pass_hash)
values (1, extensions.crypt('GANTI-PASSWORD-INI', extensions.gen_salt('bf')))
on conflict (id) do nothing;

create or replace function sa_new_code() returns text
language plpgsql volatile set search_path = public, extensions as $$
declare a text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; c text; b bytea;
begin
  loop
    b := gen_random_bytes(6); c := '';
    for i in 0..5 loop c := c || substr(a, 1 + get_byte(b,i) % length(a), 1); end loop;
    exit when not exists (select 1 from sa_voters where code = c);
  end loop;
  return c;
end $$;

create or replace function sa_get_public() returns jsonb
language sql security definer set search_path = public, extensions as $$
  select jsonb_build_object(
    'settings', (select jsonb_build_object('title',title,'deadline',deadline,'voting_open',voting_open,
                  'show_results',show_results,'server_now',now()) from sa_settings),
    'candidates', coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'unit',u.name,'photo',c.photo)
                  order by u.name, c.name) from sa_candidates c join sa_units u on u.id = c.unit_id), '[]'))
$$;

create or replace function sa_get_results() returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare s sa_settings;
begin
  select * into s from sa_settings;
  if not s.show_results then return jsonb_build_object('hidden', true, 'rows', '[]'::jsonb); end if;
  return jsonb_build_object('hidden', false, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object('id', c.id, 'votes', (select count(*) from sa_votes v where v.candidate_id = c.id)))
    from sa_candidates c), '[]'));
end $$;

create or replace function sa_check_code(p_code text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare v sa_voters;
begin
  select * into v from sa_voters where code = upper(trim(p_code));
  if not found then raise exception 'Kode tidak dikenal'; end if;
  return jsonb_build_object('name', v.name, 'voted', exists(select 1 from sa_votes where voter_id = v.id));
end $$;

create or replace function sa_cast_vote(p_code text, p_candidate uuid) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare v sa_voters; s sa_settings;
begin
  select * into s from sa_settings;
  if not s.voting_open or now() >= s.deadline then raise exception 'Voting sudah ditutup'; end if;
  select * into v from sa_voters where code = upper(trim(p_code));
  if not found then raise exception 'Kode tidak dikenal'; end if;
  if not exists (select 1 from sa_candidates where id = p_candidate) then raise exception 'Kandidat tidak ditemukan'; end if;
  insert into sa_votes (voter_id, candidate_id) values (v.id, p_candidate) on conflict (voter_id) do nothing;
  if not found then raise exception 'Kode ini sudah dipakai untuk memilih'; end if;
  return jsonb_build_object('ok', true, 'name', v.name);
end $$;

create or replace function sa_nom_info(p_token text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not exists (select 1 from sa_settings where nom_token = p_token) then raise exception 'Tautan QR tidak berlaku'; end if;
  return jsonb_build_object('units', coalesce((select jsonb_agg(u.name order by u.name) from sa_units u
    where not exists (select 1 from sa_candidates c where c.unit_id = u.id)), '[]'));
end $$;

create or replace function sa_nominate(p_token text, p_unit text, p_name text, p_photo text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare u sa_units;
begin
  if not exists (select 1 from sa_settings where nom_token = p_token) then raise exception 'Tautan QR tidak berlaku'; end if;
  if length(trim(coalesce(p_name,''))) not between 2 and 80 then raise exception 'Nama harus 2–80 karakter'; end if;
  if coalesce(p_photo,'') !~ '^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$' or length(p_photo) > 700000 then
    raise exception 'Foto tidak valid atau terlalu besar'; end if;
  select * into u from sa_units where name = p_unit for update;
  if not found then raise exception 'Kementerian/Biro tidak ditemukan'; end if;
  if exists (select 1 from sa_candidates where unit_id = u.id) then
    raise exception 'Kementerian/Biro ini sudah mengirim kandidat'; end if;
  insert into sa_candidates (name, unit_id, photo) values (trim(p_name), u.id, p_photo);
  return jsonb_build_object('ok', true);
end $$;

create or replace function sa_admin(p_pass text, p_action text, p_data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare s sa_settings; n text;
begin
  select * into s from sa_settings;
  if p_pass = 'GANTI-' || 'PASSWORD-INI' then raise exception 'Ganti password bawaan di supabase.sql dulu'; end if;
  if crypt(coalesce(p_pass,''), s.pass_hash) <> s.pass_hash then
    perform pg_sleep(1); raise exception 'Password admin salah'; end if;

  if p_action = 'settings' then
    update sa_settings set title = p_data->>'title', deadline = (p_data->>'deadline')::timestamptz,
      voting_open = (p_data->>'voting_open')::boolean, show_results = (p_data->>'show_results')::boolean where id = 1;
  elsif p_action = 'add_units' then
    for n in select trim(x) from jsonb_array_elements_text(p_data->'names') x loop
      if n <> '' then insert into sa_units(name) values (n) on conflict (name) do nothing; end if;
    end loop;
  elsif p_action = 'del_unit' then
    delete from sa_units where id = (p_data->>'id')::uuid;
  elsif p_action = 'save_candidate' then
    if coalesce(p_data->>'id','') = '' then
      insert into sa_candidates(name, unit_id, photo)
      values (trim(p_data->>'name'), (p_data->>'unit_id')::uuid, coalesce(p_data->>'photo',''));
    else
      update sa_candidates set name = trim(p_data->>'name'), unit_id = (p_data->>'unit_id')::uuid,
        photo = coalesce(p_data->>'photo', photo) where id = (p_data->>'id')::uuid;
    end if;
  elsif p_action = 'del_candidate' then
    delete from sa_candidates where id = (p_data->>'id')::uuid;
  elsif p_action = 'add_voters' then
    for n in select trim(x) from jsonb_array_elements_text(p_data->'names') x loop
      if n <> '' then insert into sa_voters(name, code) values (n, sa_new_code()); end if;
    end loop;
  elsif p_action = 'del_voter' then
    delete from sa_voters where id = (p_data->>'id')::uuid;
  elsif p_action = 'reset_votes' then
    delete from sa_votes where true;
  elsif p_action = 'new_token' then
    update sa_settings set nom_token = replace(gen_random_uuid()::text,'-','') where id = 1;
  elsif p_action = 'password' then
    if length(coalesce(p_data->>'password','')) < 8 then raise exception 'Password minimal 8 karakter'; end if;
    update sa_settings set pass_hash = crypt(p_data->>'password', gen_salt('bf')) where id = 1;
  elsif p_action <> 'get' then raise exception 'Aksi tidak dikenal';
  end if;

  return jsonb_build_object(
    'settings', (select jsonb_build_object('title',title,'deadline',deadline,'voting_open',voting_open,
                 'show_results',show_results,'nom_token',nom_token) from sa_settings),
    'units', coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',name) order by name) from sa_units), '[]'),
    'candidates', coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,'unit_id',c.unit_id,'photo',c.photo,
                 'votes',(select count(*) from sa_votes v where v.candidate_id=c.id)) order by c.created_at) from sa_candidates c), '[]'),
    'voters', coalesce((select jsonb_agg(jsonb_build_object('id',w.id,'name',w.name,'code',w.code,
                 'voted',exists(select 1 from sa_votes v where v.voter_id=w.id)) order by w.name) from sa_voters w), '[]'));
end $$;

revoke all on function sa_new_code() from public, anon, authenticated;
grant execute on function sa_get_public(), sa_get_results(), sa_check_code(text), sa_cast_vote(text,uuid),
  sa_nom_info(text), sa_nominate(text,text,text,text), sa_admin(text,text,jsonb) to anon;
