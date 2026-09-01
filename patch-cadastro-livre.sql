-- PATCH: vendedor cria a conta sozinho e entra na hora.
-- Rode só este trecho no SQL Editor (não precisa rodar o backend.sql inteiro).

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
    values (new.id, e, coalesce(nullif(eq.nome,''), split_part(e,'@',1)), 'admin', true)
    on conflict (id) do nothing;
    insert into public.equipe (email, nome, cargo, ativo)
    values (e, coalesce(nullif(eq.nome,''), split_part(e,'@',1)), 'admin', true)
    on conflict (email) do update set cargo = 'admin', ativo = true;

  elsif eq.email is not null then
    -- já cadastrado pelo admin: entra com o cargo definido lá
    insert into public.profiles (id, email, nome, cargo, ativo)
    values (new.id, e, coalesce(nullif(eq.nome,''), split_part(e,'@',1)), eq.cargo, eq.ativo)
    on conflict (id) do nothing;

  else
    -- conta nova por conta própria: entra na hora como vendedor ativo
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

-- Libera quem já tinha criado conta e ficou preso como inativo
update public.profiles set ativo = true where ativo = false;

insert into public.equipe (email, nome, cargo, ativo)
select p.email, p.nome, p.cargo, true from public.profiles p
on conflict (email) do nothing;
