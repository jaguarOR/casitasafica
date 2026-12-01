-- =============================================================
-- Casita Sáfica · Tarjeta de lealtad (5 bebidas = la 6ta gratis)
-- Pega TODO este archivo en Supabase → SQL Editor → Run.
-- Se puede volver a correr sin perder datos.
-- =============================================================

create extension if not exists pgcrypto with schema extensions;

-- ---------- Tablas ----------
create table if not exists public.clientas (
  id        uuid primary key default gen_random_uuid(),
  token     uuid not null unique default gen_random_uuid(),  -- va en el QR / link de la tarjeta
  nombre    text not null check (char_length(nombre) between 1 and 60),
  telefono  text not null unique check (telefono ~ '^[0-9]{8,15}$'),
  sellos    int  not null default 0 check (sellos >= 0),
  canjes    int  not null default 0,
  creada    timestamptz not null default now()
);

create table if not exists public.movimientos (
  id         bigint generated always as identity primary key,
  clienta_id uuid not null references public.clientas(id) on delete cascade,
  tipo       text not null check (tipo in ('sello', 'canje')),
  cantidad   int  not null default 1,
  creado     timestamptz not null default now()
);

create table if not exists public.ajustes (
  clave text primary key,
  valor text not null
);

-- Sellos necesarios para la bebida gratis
insert into public.ajustes (clave, valor) values ('meta_sellos', '5')
  on conflict (clave) do nothing;

-- Contraseña del staff de barra (CÁMBIALA, ver README)
insert into public.ajustes (clave, valor)
  values ('pin_staff', extensions.crypt('cambia-esta-clave', extensions.gen_salt('bf')))
  on conflict (clave) do nothing;

-- Nadie del público toca las tablas directo: solo a través de las funciones de abajo.
alter table public.clientas    enable row level security;
alter table public.movimientos enable row level security;
alter table public.ajustes     enable row level security;
revoke all on public.clientas, public.movimientos, public.ajustes from anon, authenticated;

-- ---------- Helpers privados ----------
create or replace function public._meta() returns int
language sql stable security definer set search_path = public as $$
  select valor::int from ajustes where clave = 'meta_sellos';
$$;

create or replace function public._pin_ok(p_pin text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare ok boolean;
begin
  select exists (select 1 from ajustes
                 where clave = 'pin_staff' and valor = crypt(coalesce(p_pin, ''), valor))
    into ok;
  if not ok then
    perform pg_sleep(1);  -- frena a quien intente adivinar la clave
    raise exception 'PIN_INCORRECTO';
  end if;
  return true;
end $$;

revoke execute on function public._meta(), public._pin_ok(text) from public, anon, authenticated;

-- ---------- Funciones públicas (clientas) ----------

-- Registro: devuelve el token de la tarjeta nueva
create or replace function public.registrar(p_nombre text, p_telefono text)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  -- Últimos 10 dígitos: "+52 55 1234 5678" y "55 1234 5678" son la misma persona
  v_tel   text := right(regexp_replace(coalesce(p_telefono, ''), '\D', '', 'g'), 10);
  v_nom   text := btrim(coalesce(p_nombre, ''));
  v_token uuid;
begin
  if char_length(v_nom) < 1 or char_length(v_nom) > 60 then raise exception 'NOMBRE_INVALIDO'; end if;
  if v_tel !~ '^[0-9]{8,15}$' then raise exception 'TELEFONO_INVALIDO'; end if;
  if exists (select 1 from clientas where telefono = v_tel) then raise exception 'YA_REGISTRADA'; end if;

  insert into clientas (nombre, telefono) values (v_nom, v_tel) returning token into v_token;
  return v_token;
end $$;

-- Ver mi tarjeta
create or replace function public.tarjeta(p_token uuid)
returns table (nombre text, sellos int, canjes int, meta int)
language sql stable security definer set search_path = public as $$
  select c.nombre, c.sellos, c.canjes, _meta() from clientas c where c.token = p_token;
$$;

-- ---------- Funciones públicas (staff, requieren clave) ----------

create or replace function public.staff_login(p_pin text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  return _pin_ok(p_pin);
end $$;

create or replace function public.staff_ver(p_pin text, p_token uuid)
returns table (token uuid, nombre text, telefono text, sellos int, canjes int, meta int)
language plpgsql stable security definer set search_path = public as $$
begin
  perform _pin_ok(p_pin);
  return query
    select c.token, c.nombre, c.telefono, c.sellos, c.canjes, _meta()
    from clientas c where c.token = p_token;
end $$;

create or replace function public.staff_buscar(p_pin text, p_telefono text)
returns table (token uuid, nombre text, telefono text, sellos int, canjes int, meta int)
language plpgsql stable security definer set search_path = public as $$
declare v_tel text := regexp_replace(coalesce(p_telefono, ''), '\D', '', 'g');
begin
  perform _pin_ok(p_pin);
  if char_length(v_tel) < 4 then raise exception 'TELEFONO_INVALIDO'; end if;
  return query
    select c.token, c.nombre, c.telefono, c.sellos, c.canjes, _meta()
    from clientas c where c.telefono like '%' || v_tel
    order by c.creada desc limit 10;
end $$;

-- Sumar sellos (1 por bebida comprada)
create or replace function public.staff_sellar(p_pin text, p_token uuid, p_cantidad int default 1)
returns int
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_sellos int;
begin
  perform _pin_ok(p_pin);
  if p_cantidad is null or p_cantidad < 1 or p_cantidad > 10 then raise exception 'CANTIDAD_INVALIDA'; end if;

  update clientas set sellos = sellos + p_cantidad
    where token = p_token returning id, sellos into v_id, v_sellos;
  if v_id is null then raise exception 'NO_EXISTE'; end if;

  insert into movimientos (clienta_id, tipo, cantidad) values (v_id, 'sello', p_cantidad);
  return v_sellos;
end $$;

-- Canjear la bebida gratis (descuenta los sellos de la meta)
create or replace function public.staff_canjear(p_pin text, p_token uuid)
returns int
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_sellos int; v_meta int := _meta();
begin
  perform _pin_ok(p_pin);

  update clientas set sellos = sellos - v_meta, canjes = canjes + 1
    where token = p_token and sellos >= v_meta
    returning id, sellos into v_id, v_sellos;

  if v_id is null then
    if exists (select 1 from clientas where token = p_token) then raise exception 'SIN_SELLOS'; end if;
    raise exception 'NO_EXISTE';
  end if;

  insert into movimientos (clienta_id, tipo, cantidad) values (v_id, 'canje', 1);
  return v_sellos;
end $$;

-- Permisos: solo estas funciones son accesibles desde la web
revoke execute on function
  public.registrar(text, text), public.tarjeta(uuid), public.staff_login(text),
  public.staff_ver(text, uuid), public.staff_buscar(text, text),
  public.staff_sellar(text, uuid, int), public.staff_canjear(text, uuid)
from public;

grant execute on function
  public.registrar(text, text), public.tarjeta(uuid), public.staff_login(text),
  public.staff_ver(text, uuid), public.staff_buscar(text, text),
  public.staff_sellar(text, uuid, int), public.staff_canjear(text, uuid)
to anon, authenticated;
