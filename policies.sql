-- Cole tudo isto no SQL Editor do Supabase e rode uma vez.
-- Admins: stanleykaue01@gmail.com e vitorsousaap2008@gmail.com

alter table public.solicitacoes enable row level security;

drop policy if exists "insert proprio" on public.solicitacoes;
drop policy if exists "select proprio ou admin" on public.solicitacoes;
drop policy if exists "update admin" on public.solicitacoes;

-- vendedor cria solicitação em nome dele mesmo
create policy "insert proprio"
on public.solicitacoes for insert to authenticated
with check (auth.uid() = vendedor_id);

-- vendedor lê as próprias; admin lê todas
create policy "select proprio ou admin"
on public.solicitacoes for select to authenticated
using (
  auth.uid() = vendedor_id
  or auth.jwt() ->> 'email' in ('stanleykaue01@gmail.com', 'vitorsousaap2008@gmail.com')
);

-- só admin aprova ou recusa
create policy "update admin"
on public.solicitacoes for update to authenticated
using (auth.jwt() ->> 'email' in ('stanleykaue01@gmail.com', 'vitorsousaap2008@gmail.com'))
with check (auth.jwt() ->> 'email' in ('stanleykaue01@gmail.com', 'vitorsousaap2008@gmail.com'));
