# PWA + Web Push — o que fazer

## Auditoria: o projeto NÃO era PWA

Faltava tudo. Não havia `manifest.json`, nem Service Worker, nem ícones
declarados, nem `display: standalone`. O `index.html` era só um redirect
com `<meta http-equiv="refresh">`, o que quebra `start_url` em PWA
instalado. Sem Service Worker não havia cache, offline nem Push.

## Arquivos criados

| Arquivo | Função |
|---|---|
| `manifest.json` | standalone, ícones, `start_url: ./index.html`, `scope: ./` |
| `sw.js` | Service Worker ÚNICO: cache da casca + `push` + `notificationclick` + `pushsubscriptionchange` |
| `push.js` | Push API, VAPID, PushSubscription, gravação no Supabase, detecção iOS |
| `push-backend.sql` | tabela `push_subscriptions` + RLS + trigger que dispara o push |
| `supabase/functions/enviar-push/index.ts` | Edge Function que assina e envia o Web Push |

## Arquivos alterados

- `index.html` — virou casca de PWA: manifest, apple-touch-icon,
  `apple-mobile-web-app-capable`, registro do SW, redirect por
  `location.replace` (preserva `start_url` e query).
- `TODOS TEMOS 18.dc.html` — helmet com manifest e metas Apple;
  `initPush()`, `togglePush()`; bloco "Notificações no aparelho" em
  Configurações; `alertaVenda` não duplica mais o aviso quando o push está ativo.
- `supabase-config.js` — campo `vapidPublicKey` (só a pública).

## Segurança — onde cada chave vive

| Chave | Onde fica | Chega ao navegador? |
|---|---|---|
| `SUPABASE_SERVICE_ROLE_KEY` | injetada automaticamente pelo Supabase no runtime da Edge Function | **Não.** Você nunca digita nem cola em lugar algum |
| `VAPID_PRIVATE_KEY` | secret da Edge Function | **Não** |
| `VAPID_PUBLIC_KEY` | secret da função + `supabase-config.js` | Sim — é pública por definição, serve só para criar a PushSubscription |
| `PUSH_HOOK_SECRET` | secret da função + tabela `app_config` (RLS sem policy, `revoke` para anon) | **Não** |
| `anonKey` | `supabase-config.js` | Sim — protegida pelas policies de RLS |

A instrução anterior ("troque `push_key` pela service_role") **estava errada
e foi removida**. O SQL corrigido usa um segredo aleatório próprio do hook,
não a service_role. A Edge Function valida esse segredo no header
`x-tt18-hook` e recusa qualquer chamada sem ele.

Nada privado é enviado ao navegador. O `supabase-config.js` contém
exatamente três valores, todos públicos: `url`, `anonKey`, `vapidPublicKey`.

Secrets que a função `enviar-push` precisa:

```
VAPID_PUBLIC_KEY
VAPID_PRIVATE_KEY
VAPID_SUBJECT
PUSH_HOOK_SECRET
```

## O SQL é seguro de rodar?

Sim. Ele só usa `create table if not exists`, `create index if not exists`,
`create or replace function` e `drop policy/trigger if exists` antes de
recriar. Não há `drop table`, `alter column` nem `truncate`. A única
remoção de dados é a linha final, que apaga assinaturas de push sem uso há
mais de 180 dias — nenhuma venda, lead ou usuário é tocado.

## Passo a passo

**1. Gerar o par VAPID**

```
npx web-push generate-vapid-keys
```

Cole a **pública** em `supabase-config.js` → `vapidPublicKey`.
A **privada** nunca entra no site.

**2. Rodar o SQL**

`push-backend.sql` inteiro no SQL Editor. Antes, gere um segredo de hook:

```
openssl rand -hex 32
```

Troque em `app_config`:
- `push_url` → `https://eprqamxwiflsgnaomaxp.functions.supabase.co/enviar-push`
- `push_hook_secret` → o valor gerado acima (**não** é a service_role)

**3. Publicar a Edge Function**

```
supabase functions deploy enviar-push --no-verify-jwt
supabase secrets set \
  VAPID_PUBLIC_KEY=<pública> \
  VAPID_PRIVATE_KEY=<privada> \
  VAPID_SUBJECT=mailto:seu@email.com \
  PUSH_HOOK_SECRET=<o mesmo segredo do SQL>
```

**4. HTTPS obrigatório.** Service Worker e Push só funcionam em HTTPS
(ou `localhost`). Hospede em Vercel, Netlify ou GitHub Pages.

## Como testar

**iPhone / iPad (iOS 16.4+)** — Push só existe no PWA instalado. Safari →
Compartilhar → Adicionar à Tela de Início → abrir pelo ícone →
Configurações → Ativar notificações. Fora do PWA o app mostra a orientação
de instalar em vez de pedir permissão.

**Android** — Chrome pede a instalação sozinho; funciona no navegador e
instalado. Ativar em Configurações.

**Teste real:** aparelho A logado como vendedor, aparelho B como admin com
o PWA **fechado**. Registre a venda em A. B recebe a notificação do
sistema. Tocando nela, o app abre em Vendas.

## Limites honestos

No iOS o som e a exibição na tela de bloqueio dependem dos ajustes do
próprio iPhone e do modo de concentração — não há como o site garantir isso.
Se o usuário forçar o fechamento do PWA, o iOS pode atrasar a entrega.
