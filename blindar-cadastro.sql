-- Blinda a criação de perfil: se der qualquer problema, o cadastro
-- continua funcionando em vez de falhar inteiro.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    insert into public.profiles (id, email, nome, cargo, ativo)
    values (
      new.id,
      lower(new.email),
      coalesce(new.raw_user_meta_data->>'nome', split_part(new.email, '@', 1)),
      case when lower(new.email) = 'stanleykaue01@gmail.com' then 'admin' else 'vendedor' end,
      true
    )
    on conflict (id) do update
      set email = excluded.email;
  exception when others then
    raise warning 'perfil nao criado para %: %', new.email, sqlerrm;
  end;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
