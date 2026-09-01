-- ============================================================
-- PATCH DE SEGURANÇA — meta, notificações e e-mail verificado
-- Seguro de rodar: só cria/substitui. Não apaga nenhum dado.
-- ============================================================

-- ------------------------------------------------------------
-- 1. Quem é o dono (única conta que pode mexer em meta)
-- ------------------------------------------------------------
create or replace function public.eh_dono()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.profiles
     where id = auth.uid() and ativo
       and lower(email) = 'stanleykaue01@gmail.com'
  )
$$;

-- ------------------------------------------------------------
-- 2. Meta trancada no banco. Vendedor e gerente leem, só o dono grava.
--    Antes isso valia apenas no JavaScript.
-- ------------------------------------------------------------
drop policy if exists "colecoes insert" on public.colecoes;
create policy "colecoes insert" on public.colecoes for insert to authenticated
with check (
  public.esta_ativo()
  and (chave <> 'despesas' or public.eh_admin())
  and (chave <> 'goal'     or public.eh_dono())
);

drop policy if exists "colecoes update" on public.colecoes;
create policy "colecoes update" on public.colecoes for update to authenticated
using (
  public.esta_ativo()
  and (chave <> 'despesas' or public.eh_admin())
  and (chave <> 'goal'     or public.eh_dono())
)
with check (
  public.esta_ativo()
  and (chave <> 'despesas' or public.eh_admin())
  and (chave <> 'goal'     or public.eh_dono())
);

drop policy if exists "colecoes delete" on public.colecoes;
create policy "colecoes delete" on public.colecoes for delete to authenticated
using (public.eh_admin() and (chave <> 'goal' or public.eh_dono()));

-- ------------------------------------------------------------
-- 3. Notificação: só tipos previstos e destinatário válido.
--    Fecha o spam de aviso falso.
-- ------------------------------------------------------------
drop policy if exists "notif insert" on public.notificacoes;
create policy "notif insert" on public.notificacoes for insert to authenticated
with check (
  public.esta_ativo()
  and autor_id = auth.uid()
  and destinatario in ('todos','gestores','admin')
  and tipo in ('venda','lead','cliente','crm','equipe','meta','treino','produto','sistema')
  and length(coalesce(titulo, '')) between 1 and 120
  and length(coalesce(descricao, '')) <= 400
);

-- ninguém edita nem apaga notificação alheia (só o admin, já coberto)
drop policy if exists "notif update bloqueado" on public.notificacoes;
create policy "notif update bloqueado" on public.notificacoes for update to authenticated
using (public.eh_admin()) with check (public.eh_admin());

-- ------------------------------------------------------------
-- 4. E-mail verificado é obrigatório para usar o sistema.
--    O perfil só nasce ativo depois que o código chegou por e-mail.
-- ------------------------------------------------------------
create or replace function public.esta_ativo()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1
      from public.profiles p
      join auth.users u on u.id = p.id
     where p.id = auth.uid()
       and p.ativo
       and u.email_confirmed_at is not null
  )
$$;

create or replace function public.meu_cargo()
returns text language sql stable security definer set search_path = public as $$
  select p.cargo
    from public.profiles p
    join auth.users u on u.id = p.id
   where p.id = auth.uid()
     and p.ativo
     and u.email_confirmed_at is not null
$$;

-- ------------------------------------------------------------
-- 5. Um e-mail, uma conta. Bloqueia domínios descartáveis.
-- ------------------------------------------------------------
create or replace function public.barrar_email_descartavel()
returns trigger language plpgsql security definer set search_path = public, auth as $$
declare
  dominio text := lower(split_part(new.email, '@', 2));
  lixo text[] := array[
    'mailinator.com','tempmail.com','temp-mail.org','guerrillamail.com',
    '10minutemail.com','yopmail.com','trashmail.com','sharklasers.com',
    'getnada.com','dispostable.com','fakeinbox.com','throwawaymail.com',
    'maildrop.cc','mintemail.com','tempr.email','emailondeck.com'
  ];
begin
  if dominio = any(lixo) then
    raise exception 'E-mail temporário não é aceito. Use seu e-mail real.';
  end if;
  return new;
end $$;

drop trigger if exists barrar_descartavel on auth.users;
create trigger barrar_descartavel
  before insert on auth.users
  for each row execute function public.barrar_email_descartavel();

create unique index if not exists profiles_email_unico
  on public.profiles (lower(email));

-- ------------------------------------------------------------
-- 6. Conferência
-- ------------------------------------------------------------
select tablename, policyname, cmd
  from pg_policies
 where schemaname = 'public'
 order by tablename, policyname;
