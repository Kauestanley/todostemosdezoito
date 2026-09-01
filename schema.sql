-- Sincronização em tempo real de TODAS as coleções do app.
-- Cole no SQL Editor do Supabase e rode uma vez.
-- Admins: stanleykaue01@gmail.com e vitorsousaap2008@gmail.com

create table if not exists public.colecoes (
  chave text primary key,
  dados jsonb not null default '[]'::jsonb,
  atualizado_por text,
  updated_at timestamptz not null default now()
);

alter table public.colecoes enable row level security;

drop policy if exists "colecoes select" on public.colecoes;
drop policy if exists "colecoes upsert" on public.colecoes;
drop policy if exists "colecoes update" on public.colecoes;

-- todo mundo autenticado lê (o app já filtra por permissão na interface)
create policy "colecoes select"
on public.colecoes for select to authenticated
using (true);

create policy "colecoes upsert"
on public.colecoes for insert to authenticated
with check (true);

create policy "colecoes update"
on public.colecoes for update to authenticated
using (true) with check (true);

-- publica a tabela no Realtime
alter publication supabase_realtime add table public.colecoes;

-- linhas iniciais
insert into public.colecoes (chave, dados) values
  ('leads', '[]'::jsonb),
  ('sales', '[]'::jsonb),
  ('produtos', '[]'::jsonb),
  ('treinos', '[]'::jsonb),
  ('despesas', '[]'::jsonb),
  ('members', '[]'::jsonb),
  ('pending', '[]'::jsonb),
  ('notifs', '[]'::jsonb),
  ('goal', '0'::jsonb)
on conflict (chave) do nothing;
