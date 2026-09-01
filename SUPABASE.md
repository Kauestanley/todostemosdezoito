# Supabase — o que configurar

## 1. Credenciais
Abra `supabase-config.js` e preencha `url` e `anonKey` (Project Settings → API).
Apenas a **anon key**. A `service_role` nunca vai para o frontend.

Com bundler, troque pelos envs:
- Vite: `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`
- Next: `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`

## 2. Autenticação

Cada pessoa cria a **própria senha** no primeiro acesso, na tela Solicitações
("Primeiro acesso — criar senha", mínimo 8 caracteres). Nos acessos seguintes,
entra com essa senha. Nada é derivado do e-mail e não há segredo no frontend:
a anon key sozinha não autentica ninguém, então o RLS continua sendo a barreira real.

Em Authentication → Sign In / Providers → Email: mantenha **Email** habilitado e
**desligue "Confirm email"**. Sem SMTP próprio o Supabase não deixa editar os
templates, então a confirmação por e-mail travaria o primeiro acesso.

A sessão fica persistida pelo supabase-js e é restaurada sozinha no reload.

## 3. Policies de RLS necessárias

Rode **dois** arquivos no SQL Editor, na ordem:

1. `policies.sql` — policies da tabela `solicitacoes`
2. `schema.sql` — cria a tabela `colecoes` (leads, vendas, produtos, treinos,
   despesas, membros, acessos, notificações e meta), suas policies e publica
   no Realtime

Os dois já vêm com os administradores `stanleykaue01@gmail.com` e
`vitorsousaap2008@gmail.com`. Para adicionar outro, acrescente o e-mail nas
listas `in (...)` e rode de novo.

## 3b. O que sincroniza

Tudo. As solicitações usam a tabela `solicitacoes` (uma linha por solicitação).
As demais coleções usam `colecoes` (uma linha por coleção, conteúdo em `jsonb`),
gravadas separadamente — editar um lead não sobrescreve uma venda. A escrita é
last-write-wins por coleção: se duas pessoas alterarem a MESMA coleção no mesmo
segundo, a última prevalece.

O localStorage passa a ser só cache de leitura, para o app abrir instantaneamente
antes de a rede responder.

## 4. Realtime
Database → Replication → `supabase_realtime`: a tabela `solicitacoes` precisa estar
publicada. O app escuta INSERT, UPDATE e DELETE via `postgres_changes`.

## 5. Testar em dois aparelhos
1. Aparelho A entra como vendedor e envia uma solicitação.
2. Aparelho B (admin) vê a solicitação chegar em 1–2s, sem recarregar.
3. Admin aprova; o status muda no aparelho A na hora.

Se a lista vier vazia ou o envio falhar, o problema é policy de RLS ou sessão
Supabase não autenticada — a mensagem exata e o botão de autenticar aparecem no
topo da tela Solicitações.
