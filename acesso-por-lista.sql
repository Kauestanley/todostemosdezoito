-- ============================================================
-- ACESSO POR LISTA — dispensa o e-mail de confirmação.
-- Só quem o administrador cadastrar em "Equipe" consegue usar o app.
-- Seguro rodar mais de uma vez. Não apaga nada.
-- ============================================================

-- 1. Ao criar a conta, o perfil só nasce ATIVO se o e-mail estiver liberado.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  convite public.equipe%rowtype;
  eh_dono boolean;
begin
  begin
    eh_dono := lower(new.email) = 'stanleykaue01@gmail.com';
    select * into convite from public.equipe where email = lower(new.email) limit 1;

    insert into public.profiles (id, email, nome, cargo, ativo)
    values (
      new.id,
      lower(new.email),
      coalesce(convite.nome, new.raw_user_meta_data->>'nome', split_part(new.email, '@', 1)),
      case when eh_dono then 'admin' else coalesce(convite.cargo, 'vendedor') end,
      -- liberado = dono, ou e-mail que o administrador cadastrou
      (eh_dono or convite.email is not null)
    )
    on conflict (id) do update set email = excluded.email;
  exception when others then
    raise warning 'perfil nao criado para %: %', new.email, sqlerrm;
  end;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 2. Se o administrador cadastrar o e-mail DEPOIS que a pessoa tentou entrar,
--    o perfil dela é liberado automaticamente.
create or replace function public.liberar_ao_convidar()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.profiles
     set ativo = true,
         cargo = coalesce(new.cargo, cargo),
         nome  = case when nome is null or nome = '' then new.nome else nome end
   where email = lower(new.email);
  return new;
end $$;

drop trigger if exists equipe_libera_perfil on public.equipe;
create trigger equipe_libera_perfil
  after insert or update on public.equipe
  for each row execute function public.liberar_ao_convidar();

-- 3. Consulta pública e barata: "este e-mail pode criar conta?"
--    Não revela a lista, só responde sim ou não.
create or replace function public.email_liberado(p_email text)
returns boolean language sql security definer stable set search_path = public as $$
  select lower(p_email) = 'stanleykaue01@gmail.com'
      or exists (select 1 from public.equipe where email = lower(p_email))
      or exists (select 1 from public.profiles where email = lower(p_email) and ativo);
$$;

grant execute on function public.email_liberado(text) to anon, authenticated;

-- 4. Libera quem já entrou antes desta mudança, para ninguém ficar de fora.
insert into public.equipe (email, nome, cargo, ativo)
select p.email, coalesce(p.nome, ''), p.cargo, true
  from public.profiles p
 where p.ativo
   and not exists (select 1 from public.equipe e where e.email = p.email)
on conflict (email) do nothing;
