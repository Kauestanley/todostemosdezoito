-- ============================================================
-- WEB PUSH — tabela de assinaturas + disparo automático
-- Rode este arquivo inteiro no SQL Editor do Supabase.
-- ============================================================

-- 1. Uma linha por APARELHO (o mesmo usuário pode ter iPhone + Mac + Android)
create table if not exists public.push_subscriptions (
  endpoint      text primary key,
  user_id       uuid not null references auth.users(id) on delete cascade,
  p256dh        text not null,
  auth          text not null,
  aparelho      text,
  user_agent    text,
  criado_em     timestamptz not null default now(),
  atualizado_em timestamptz not null default now()
);
create index if not exists push_subs_user on public.push_subscriptions(user_id);

alter table public.push_subscriptions enable row level security;

drop policy if exists "push: dono lê" on public.push_subscriptions;
create policy "push: dono lê" on public.push_subscriptions
  for select using (auth.uid() = user_id);

drop policy if exists "push: dono grava" on public.push_subscriptions;
create policy "push: dono grava" on public.push_subscriptions
  for insert with check (auth.uid() = user_id);

drop policy if exists "push: dono atualiza" on public.push_subscriptions;
create policy "push: dono atualiza" on public.push_subscriptions
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "push: dono apaga" on public.push_subscriptions;
create policy "push: dono apaga" on public.push_subscriptions
  for delete using (auth.uid() = user_id);

-- 2. Extensões para o banco chamar a Edge Function sozinho
create extension if not exists pg_net with schema extensions;

-- 3. Configuração privada do banco. Sem nenhuma policy = o frontend (anon)
--    recebe zero linhas; só funções security definer conseguem ler.
create table if not exists public.app_config (
  chave text primary key,
  valor text not null
);
alter table public.app_config enable row level security;
revoke all on public.app_config from anon, authenticated;

-- >>> AQUI NÃO VAI SERVICE_ROLE. <<<
-- push_hook_secret é uma senha aleatória que SÓ o banco e a Edge Function conhecem.
-- Gere com:  openssl rand -hex 32
-- e registre o MESMO valor como segredo da função:
--   supabase secrets set PUSH_HOOK_SECRET=<o mesmo valor>
insert into public.app_config (chave, valor) values
  ('push_url',         'https://eprqamxwiflsgnaomaxp.supabase.co/functions/v1/swift-task'),
  ('push_hook_secret', 'lTo4gucbng4x_3JZzRHltiTYFfdtJksM')
on conflict (chave) do update set valor = excluded.valor;

-- 4. Toda notificação inserida vira um Web Push
create or replace function public.disparar_push()
returns trigger language plpgsql security definer set search_path = public, extensions as $$
declare
  destino text;
  segredo text;
begin
  select valor into destino from public.app_config where chave = 'push_url';
  select valor into segredo from public.app_config where chave = 'push_hook_secret';
  if destino is null or segredo is null then return new; end if;

  perform net.http_post(
    url     := destino,
    headers := jsonb_build_object(
      'Content-Type',    'application/json',
      'x-tt18-hook',     segredo
    ),
    body := jsonb_build_object(
      'titulo',   new.titulo,
      'corpo',    new.descricao,
      'tipo',     new.tipo,
      'ref',      new.ref,
      'autor_id', new.autor_id,
      'alvo',     new.alvo
    )
  );
  return new;
end $$;

drop trigger if exists on_notificacao_push on public.notificacoes;
create trigger on_notificacao_push
  after insert on public.notificacoes
  for each row execute function public.disparar_push();

-- 5. Limpeza de assinaturas mortas (a Edge Function também apaga as 404/410)
delete from public.push_subscriptions
 where atualizado_em < now() - interval '180 days';
