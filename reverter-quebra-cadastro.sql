-- ============================================================
-- REVERTE o que pode ter quebrado o cadastro.
-- Mantém RLS, meta trancada e notificações validadas.
-- ============================================================

-- 1. Gatilho em auth.users: era o principal suspeito de derrubar o signup.
drop trigger if exists barrar_descartavel on auth.users;
drop function if exists public.barrar_email_descartavel();

-- 2. Índice único no e-mail do perfil: se o perfil já existisse,
--    o cadastro quebrava na criação automática do profile.
drop index if exists public.profiles_email_unico;

-- 3. Diagnóstico: mostra se sobrou algum gatilho estranho em auth.users
select tgname as gatilho
  from pg_trigger
 where tgrelid = 'auth.users'::regclass
   and not tgisinternal;
