-- ============================================================
-- TODOS TEMOS 18 — backend completo
-- Cole TUDO no SQL Editor do Supabase e rode uma vez.
-- Seguro rodar de novo: tudo é idempotente.
-- ============================================================

-- ------------------------------------------------------------
-- 1. EQUIPE — o administrador cadastra quem pode entrar.
--    Sem passar por aqui, ninguém obtém cargo nem acesso.
-- ------------------------------------------------------------
create table if not exists public.equipe (
  email      text primary key,
  nome       text not null default '',
  cargo      text not null default 'vendedor' check (cargo in ('admin','gerente','vendedor')),
  ativo      boolean not null default true,
  criado_por text,
  created_at timestamptz not null default now()
);

-- ------------------------------------------------------------
-- 2. PROFILES — cargo real de cada conta autenticada.
--    Fonte da verdade para permissão. O frontend não decide isso.
-- ------------------------------------------------------------
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  email      text unique not null,
  nome       text not null default '',
  cargo      text not null default 'vendedor' check (cargo in ('admin','gerente','vendedor')),
  ativo      boolean not null default true,
  updated_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

-- ------------------------------------------------------------
-- 3. Ao criar conta, o perfil nasce com o cargo definido na equipe.
--    Primeira conta do sistema vira admin (bootstrap do dono).
-- ------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  e   text := lower(new.email);
  eq  public.equipe%rowtype;
  primeiro boolean;
begin
  select not exists (select 1 from public.profiles where cargo = 'admin') into primeiro;
  select * into eq from public.equipe where email = e;

  if primeiro then
    insert into public.profiles (id, email, nome, cargo, ativo)
    values (new.id, e, coalesce(eq.nome, split_part(e,'@',1)), 'admin', true)
    on conflict (id) do nothing;
    insert into public.equipe (email, nome, cargo, ativo)
    values (e, coalesce(eq.nome, split_part(e,'@',1)), 'admin', true)
    on conflict (email) do update set cargo = 'admin', ativo = true;
  elsif eq.email is not null then
    insert into public.profiles (id, email, nome, cargo, ativo)
    values (new.id, e, coalesce(nullif(eq.nome,''), split_part(e,'@',1)), eq.cargo, eq.ativo)
    on conflict (id) do nothing;
  else
    -- qualquer pessoa cria a própria conta e entra na hora como vendedor
    insert into public.profiles (id, email, nome, cargo, ativo)
    values (new.id, e, split_part(e,'@',1), 'vendedor', true)
    on conflict (id) do nothing;
    -- e aparece sozinha na lista de equipe do administrador
    insert into public.equipe (email, nome, cargo, ativo)
    values (e, split_part(e,'@',1), 'vendedor', true)
    on conflict (email) do nothing;
  end if;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Mudou o cargo/status na equipe? O perfil acompanha na hora.
create or replace function public.sync_equipe_profile()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.profiles
     set cargo = new.cargo, ativo = new.ativo,
         nome = case when new.nome <> '' then new.nome else nome end,
         updated_at = now()
   where email = new.email;
  return new;
end $$;

drop trigger if exists on_equipe_updated on public.equipe;
create trigger on_equipe_updated
  after update on public.equipe
  for each row execute function public.sync_equipe_profile();

-- ------------------------------------------------------------
-- 4. Helpers de permissão (SECURITY DEFINER evita recursão em RLS)
-- ------------------------------------------------------------
create or replace function public.meu_cargo()
returns text language sql stable security definer set search_path = public as $$
  select cargo from public.profiles where id = auth.uid() and ativo
$$;

create or replace function public.eh_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.meu_cargo() = 'admin', false)
$$;

create or replace function public.eh_gestor()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.meu_cargo() in ('admin','gerente'), false)
$$;

create or replace function public.esta_ativo()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and ativo)
$$;

-- ------------------------------------------------------------
-- 5. NOTIFICAÇÕES — persistentes no banco, entregues por Realtime
-- ------------------------------------------------------------
create table if not exists public.notificacoes (
  id           uuid primary key default gen_random_uuid(),
  tipo         text not null default 'geral',
  titulo       text not null,
  descricao    text not null default '',
  autor_id     uuid references auth.users(id) on delete set null,
  autor_nome   text not null default '',
  autor_email  text not null default '',
  registro_id  text,
  destinatario text not null default 'todos' check (destinatario in ('todos','gestores','admin')),
  created_at   timestamptz not null default now()
);
create index if not exists notificacoes_created_idx on public.notificacoes (created_at desc);

-- leitura por usuário (uma notificação, vários destinatários)
create table if not exists public.notificacoes_lidas (
  notificacao_id uuid references public.notificacoes(id) on delete cascade,
  user_id        uuid references auth.users(id) on delete cascade,
  lida_em        timestamptz not null default now(),
  primary key (notificacao_id, user_id)
);

-- ------------------------------------------------------------
-- 6. RLS
-- ------------------------------------------------------------
alter table public.equipe              enable row level security;
alter table public.profiles            enable row level security;
alter table public.notificacoes        enable row level security;
alter table public.notificacoes_lidas  enable row level security;
alter table public.colecoes            enable row level security;
alter table public.solicitacoes        enable row level security;


-- limpa policies de execuções anteriores
drop policy if exists "colecoes insert" on public.colecoes;
drop policy if exists "colecoes select" on public.colecoes;
drop policy if exists "colecoes update" on public.colecoes;
drop policy if exists "sol insert" on public.solicitacoes;
drop policy if exists "sol select" on public.solicitacoes;
drop policy if exists "sol update" on public.solicitacoes;
drop policy if exists "profiles select" on public.profiles;
drop policy if exists "profiles update proprio" on public.profiles;
drop policy if exists "profiles admin" on public.profiles;
drop policy if exists "equipe select" on public.equipe;
drop policy if exists "equipe admin" on public.equipe;
drop policy if exists "notif select" on public.notificacoes;
drop policy if exists "notif insert" on public.notificacoes;
drop policy if exists "notif admin" on public.notificacoes;
drop policy if exists "lidas proprio" on public.notificacoes_lidas;
drop policy if exists "colecoes upsert" on public.colecoes;
drop policy if exists "insert proprio" on public.solicitacoes;
drop policy if exists "select proprio ou admin" on public.solicitacoes;
drop policy if exists "update admin" on public.solicitacoes;

-- PROFILES: cada um lê o próprio; gestor lê todos; só admin altera cargo
create policy "profiles select" on public.profiles for select to authenticated
using (id = auth.uid() or public.eh_gestor());

create policy "profiles update proprio" on public.profiles for update to authenticated
using (id = auth.uid()) with check (id = auth.uid() and cargo = public.meu_cargo());

create policy "profiles admin" on public.profiles for all to authenticated
using (public.eh_admin()) with check (public.eh_admin());

-- EQUIPE: gestor lê, só admin escreve
create policy "equipe select" on public.equipe for select to authenticated
using (public.eh_gestor());

create policy "equipe admin" on public.equipe for all to authenticated
using (public.eh_admin()) with check (public.eh_admin());

-- NOTIFICAÇÕES: destinatário certo lê; qualquer ativo cria (o app registra eventos)
create policy "notif select" on public.notificacoes for select to authenticated
using (
  public.esta_ativo() and (
    destinatario = 'todos'
    or (destinatario = 'gestores' and public.eh_gestor())
    or (destinatario = 'admin'    and public.eh_admin())
    or autor_id = auth.uid()
  )
);

create policy "notif insert" on public.notificacoes for insert to authenticated
with check (public.esta_ativo() and autor_id = auth.uid());

create policy "notif admin" on public.notificacoes for all to authenticated
using (public.eh_admin()) with check (public.eh_admin());

-- LIDAS: cada um marca as próprias
create policy "lidas proprio" on public.notificacoes_lidas for all to authenticated
using (user_id = auth.uid()) with check (user_id = auth.uid());

-- COLEÇÕES (leads, vendas, produtos, treinos, despesas, meta):
-- leitura para conta ativa; escrita para conta ativa; despesas só gestor.

create policy "colecoes select" on public.colecoes for select to authenticated
using (public.esta_ativo() and (chave <> 'despesas' or public.eh_admin()));

create policy "colecoes insert" on public.colecoes for insert to authenticated
with check (public.esta_ativo() and (chave <> 'despesas' or public.eh_admin()));

create policy "colecoes update" on public.colecoes for update to authenticated
using (public.esta_ativo() and (chave <> 'despesas' or public.eh_admin()))
with check (public.esta_ativo() and (chave <> 'despesas' or public.eh_admin()));

-- SOLICITAÇÕES: vendedor as próprias, gestor todas, só gestor decide

create policy "sol insert" on public.solicitacoes for insert to authenticated
with check (public.esta_ativo() and auth.uid() = vendedor_id);

create policy "sol select" on public.solicitacoes for select to authenticated
using (public.esta_ativo() and (auth.uid() = vendedor_id or public.eh_gestor()));

create policy "sol update" on public.solicitacoes for update to authenticated
using (public.eh_gestor()) with check (public.eh_gestor());

-- ------------------------------------------------------------
-- 7. Realtime
-- ------------------------------------------------------------
do $$ begin
  alter publication supabase_realtime add table public.notificacoes;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.profiles;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.equipe;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.colecoes;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.solicitacoes;
exception when duplicate_object then null; end $$;

-- ------------------------------------------------------------
-- 8. Promove as contas que já existem hoje
-- ------------------------------------------------------------
insert into public.equipe (email, nome, cargo, ativo) values
  ('stanleykaue01@gmail.com',   'Stanley Kaue', 'admin', true),
  ('vitorsousaap2008@gmail.com','Vitor Sousa',  'admin', true)
on conflict (email) do update set cargo = 'admin', ativo = true;

-- Cria o perfil de quem JÁ tinha conta no Auth antes deste script existir.
-- (o trigger só vale para contas novas)
insert into public.profiles (id, email, nome, cargo, ativo)
select u.id,
       lower(u.email),
       coalesce(nullif(e.nome,''), split_part(u.email,'@',1)),
       coalesce(e.cargo, 'vendedor'),
       coalesce(e.ativo, false)
  from auth.users u
  left join public.equipe e on e.email = lower(u.email)
 where not exists (select 1 from public.profiles p where p.id = u.id)
on conflict (id) do nothing;

update public.profiles p
   set cargo = e.cargo, ativo = e.ativo
  from public.equipe e
 where p.email = e.email;
