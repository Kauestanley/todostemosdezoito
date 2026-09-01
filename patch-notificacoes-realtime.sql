-- ============================================================
-- CORRIGE A ENTREGA DAS NOTIFICAÇÕES EM TEMPO REAL
-- Seguro rodar mais de uma vez. Não apaga nada.
-- ============================================================

-- 1. Sem REPLICA IDENTITY FULL o Realtime não consegue avaliar as políticas
--    que olham colunas da linha (destinatario, autor_id) e simplesmente
--    não entrega o evento para ninguém.
alter table public.notificacoes       replica identity full;
alter table public.notificacoes_lidas replica identity full;
alter table public.colecoes           replica identity full;
alter table public.equipe             replica identity full;
alter table public.profiles           replica identity full;
alter table public.solicitacoes       replica identity full;

-- 2. Garante que as tabelas estão na publicação do Realtime.
do $$ begin alter publication supabase_realtime add table public.notificacoes;
exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.colecoes;
exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.equipe;
exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.profiles;
exception when duplicate_object then null; end $$;

-- 3. Diagnóstico: o que está publicado hoje.
select schemaname, tablename
  from pg_publication_tables
 where pubname = 'supabase_realtime'
 order by tablename;
