-- PATCH: remover a pessoa no Supabase apaga todo o rastro dela.
-- Rode este trecho no SQL Editor.

-- 1. Apagar o usuário em Authentication → Users limpa também equipe e leituras.
--    (profiles e notificacoes_lidas já caem por ON DELETE CASCADE)
create or replace function public.limpar_usuario_removido()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from public.equipe where email = lower(old.email);
  return old;
end $$;

drop trigger if exists on_auth_user_deleted on auth.users;
create trigger on_auth_user_deleted
  after delete on auth.users
  for each row execute function public.limpar_usuario_removido();

-- 2. Remover a pessoa da tabela equipe também apaga a conta do perfil,
--    encerrando o acesso dela em qualquer aparelho.
create or replace function public.limpar_equipe_removida()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from public.profiles where email = old.email;
  return old;
end $$;

drop trigger if exists on_equipe_deleted on public.equipe;
create trigger on_equipe_deleted
  after delete on public.equipe
  for each row execute function public.limpar_equipe_removida();

-- 3. Limpa resíduos de contas que já foram apagadas antes deste patch
delete from public.equipe e
 where not exists (select 1 from auth.users u where lower(u.email) = e.email);

delete from public.profiles p
 where not exists (select 1 from auth.users u where u.id = p.id);
