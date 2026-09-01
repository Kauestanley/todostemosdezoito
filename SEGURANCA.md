# Segurança — o que fazer no Supabase

## 1. Rodar o SQL

`patch-seguranca.sql` no SQL Editor. Fecha:

- **Meta** agora é trancada no banco. Só `stanleykaue01@gmail.com` grava,
  via função `eh_dono()`. Antes valia só no JavaScript.
- **Notificações** só aceitam tipos e destinatários previstos, com limite de
  tamanho. Fim do spam de aviso falso.
- **`esta_ativo()` e `meu_cargo()`** agora exigem `email_confirmed_at`.
  Conta sem e-mail confirmado não lê nem grava nada.
- **Índice único** em `lower(email)` do perfil: um e-mail, uma conta.
- **Trigger** que barra 16 domínios de e-mail temporário.

## 2. Ligar o código por e-mail

Authentication → **Sign In / Providers** → Email:

- ✅ **Confirm email** — ligado
- ✅ **Secure email change** — ligado

Authentication → **Email Templates** → **Confirm signup**. Troque o corpo por:

```html
<h2>Seu código de acesso</h2>
<p>Use este código para entrar no TODOS TEMOS 18:</p>
<p style="font-size:32px;letter-spacing:8px;font-weight:700">{{ .Token }}</p>
<p>O código vale por 1 hora. Se não foi você, ignore este e-mail.</p>
```

O importante é usar `{{ .Token }}` (código de 6 dígitos) em vez de
`{{ .ConfirmationURL }}` (link).

Authentication → **Rate Limits**: deixe "Emails per hour" em um valor baixo
(4 é suficiente) para ninguém varrer e-mails.

## 3. Como fica o fluxo

1. Pessoa põe e-mail + senha → "Criar conta e entrar"
2. Tela pede o **código de 6 dígitos** que chegou no e-mail
3. Confirma → entra direto, sessão persistente

Se a pessoa tentar entrar com uma conta que nunca confirmou, o app reenvia o
código e volta para a tela do código automaticamente.

## Estado da segurança depois disso

| Item | Situação |
|---|---|
| Chaves privadas no navegador | nenhuma |
| RLS | ativo nas 8 tabelas |
| Admin | trancada no banco (`eh_admin`) |
| Meta | trancada no banco (`eh_dono`) |
| Despesas | só admin |
| E-mail falso / duplicado | bloqueado |
| Conta desativada ou removida | perde acesso na hora |
