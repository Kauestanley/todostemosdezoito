// Fonte única das solicitações: Supabase (tabela public.solicitacoes).
// Nada aqui usa localStorage — os dados vivem no banco e chegam por Realtime.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const cfg = (typeof window !== 'undefined' && window.TT18_SUPABASE) || {};
export const configurado = !!(cfg.url && cfg.anonKey && cfg.url.indexOf('SEU-PROJETO') < 0);

export const supabase = configurado
  ? createClient(cfg.url, cfg.anonKey, {
      auth: {
        // Sessão gravada no aparelho e renovada sozinha: sobrevive a fechar o
        // navegador, reiniciar o celular e perder conexão. Só cai no signOut.
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: false,
        storageKey: 'tt18-auth',
        storage: (typeof window !== 'undefined' && window.localStorage) || undefined
      },
      realtime: { params: { eventsPerSecond: 10 } }
    })
  : null;

// Traduz erros técnicos do servidor para linguagem de gente.
export function traduzErro(err) {
  const m = String((err && err.message) || err || '').toLowerCase();
  if (!m) return 'Erro inesperado. Tente novamente.';
  if (m.indexOf('invalid login') >= 0 || m.indexOf('invalid credentials') >= 0) return 'E-mail ou senha incorretos.';
  if (m.indexOf('already registered') >= 0 || m.indexOf('already been registered') >= 0) return 'Esta conta já existe. Use “Já tenho senha” para entrar.';
  if (m.indexOf('email not confirmed') >= 0) return 'E-mail ainda não confirmado.';
  if (m.indexOf('password') >= 0 && m.indexOf('least') >= 0) return 'A senha precisa ter ao menos 8 caracteres.';
  if (m.indexOf('row-level security') >= 0 || m.indexOf('permission') >= 0) return 'Você não tem permissão para esta ação.';
  if (m.indexOf('failed to fetch') >= 0 || m.indexOf('network') >= 0) return 'Sem conexão. Verifique a internet e tente de novo.';
  if (m.indexOf('jwt') >= 0 || m.indexOf('session') >= 0) return 'Sessão expirada. Entre novamente.';
  if (m.indexOf('rate limit') >= 0 || m.indexOf('too many') >= 0 || m.indexOf('security purposes') >= 0) return 'Muitos envios seguidos. Aguarde alguns minutos.';
  if (m.indexOf('database error') >= 0 || m.indexOf('unexpected_failure') >= 0) return 'O servidor recusou o cadastro. Tente entrar com “Já tenho senha”.';
  if (m.indexOf('temporário') >= 0 || m.indexOf('temporario') >= 0) return 'E-mail temporário não é aceito. Use seu e-mail real.';
  if (m.indexOf('user not found') >= 0) return 'Não encontramos essa conta. Crie sua senha no primeiro acesso.';
  console.warn('[tt18] erro não traduzido:', err);
  return String((err && err.message) || 'Erro inesperado.');
}

export const TABELA = 'solicitacoes';

// Autenticação por senha escolhida pelo próprio usuário — nada derivado do e-mail.
// O JWT resultante é o que faz auth.uid() valer nas policies de RLS.
// Cadastro exige confirmação do e-mail por link: sem isso o perfil
// não passa por esta_ativo() no banco.
// O administrador libera o e-mail em "Equipe". Só quem está na lista cria conta.
export async function emailLiberado(email) {
  if (!supabase) return true;
  try {
    const { data, error } = await supabase.rpc('email_liberado', { p_email: String(email).trim().toLowerCase() });
    if (error) { console.warn('[tt18] checagem de acesso', error.message); return true; }
    return data !== false;
  } catch (e) { return true; }
}

export async function criarConta(email, senha) {
  if (!supabase) return { user: null, error: new Error('Supabase não configurado.') };
  if (!senha || String(senha).length < 8) {
    return { user: null, error: new Error('A senha precisa ter ao menos 8 caracteres.') };
  }
  const { data, error } = await supabase.auth.signUp({ email, password: senha });

  if (error) {
    const m = String(error.message || '');
    // Conta já existe: em vez de errar, tenta entrar com a senha informada.
    if (/already|registered|exists|duplicate/i.test(m)) {
      return await entrar(email, senha);
    }
    // Já pediu confirmação há pouco: não é erro, é só esperar o e-mail.
    if (/rate|limit|seconds|security purposes/i.test(m)) {
      return { user: null, error: null, precisaCodigo: true };
    }
    return { user: null, error };
  }

  // Usuário retornado sem identities = e-mail já cadastrado (Supabase esconde isso).
  if (data.user && Array.isArray(data.user.identities) && data.user.identities.length === 0) {
    return await entrar(email, senha);
  }
  if (!data.session) return { user: null, error: null, precisaCodigo: true };
  return { user: data.user, error: null };
}

// Reenvia o link de confirmação (botão "não recebi").
export async function reenviarCodigo(email) {
  if (!supabase) return { error: new Error('Supabase não configurado.') };
  const { error } = await supabase.auth.resend({ type: 'signup', email });
  return { error };
}

export async function entrar(email, senha) {
  if (!supabase) return { user: null, error: new Error('Supabase não configurado.') };
  const { data, error } = await supabase.auth.signInWithPassword({ email, password: senha });
  if (error) {
    // Conta criada e nunca confirmada: volta ao passo do link SEM reenviar
    // e-mail (o reenvio é só pelo botão explícito, para não furar o limite).
    if (/not confirmed|confirm/i.test(error.message || '')) {
      return { user: null, error: null, precisaCodigo: true };
    }
    return { user: null, error };
  }
  return { user: data && data.user, error: null };
}

export async function usuarioAtual() {
  if (!supabase) return null;
  // getSession lê o token gravado no aparelho e só vai à rede se precisar renovar.
  const { data } = await supabase.auth.getSession();
  return (data && data.session && data.session.user) || null;
}

// Avisa quando a sessão é renovada, recuperada ou encerrada.
export function aoMudarSessao(cb) {
  if (!supabase) return () => {};
  const { data } = supabase.auth.onAuthStateChange((evento, sessao) => cb(evento, sessao));
  return () => { try { data.subscription.unsubscribe(); } catch (e) {} };
}

export async function sair() {
  if (!supabase) return;
  try { await supabase.auth.signOut(); } catch (e) {}
}

export async function listar() {
  if (!supabase) return { data: [], error: new Error('Supabase não configurado.') };
  const { data, error } = await supabase
    .from(TABELA)
    .select('*')
    .order('created_at', { ascending: false })
    .limit(300);
  return { data: data || [], error };
}

export async function criar(dados) {
  if (!supabase) return { data: null, error: new Error('Supabase não configurado.') };
  const user = await usuarioAtual();
  const linha = {
    vendedor_id: dados.vendedor_id || (user && user.id) || null,
    cliente_nome: dados.cliente_nome || '',
    cliente_telefone: dados.cliente_telefone || '',
    servico: dados.servico || '',
    observacao: dados.observacao || '',
    status: 'pendente'
  };
  const { data, error } = await supabase.from(TABELA).insert(linha).select().single();
  return { data, error };
}

export async function alterarStatus(id, status, observacao) {
  if (!supabase) return { data: null, error: new Error('Supabase não configurado.') };
  const patch = { status, updated_at: new Date().toISOString() };
  if (observacao !== undefined && observacao !== null) patch.observacao = observacao;
  const { data, error } = await supabase.from(TABELA).update(patch).eq('id', id).select().maybeSingle();
  if (error) return { data: null, error };
  if (!data) {
    return { data: null, error: new Error('Sem permissão para alterar esta solicitação — apenas administradores aprovam ou recusam.') };
  }
  return { data, error: null };
}

export const aprovar = (id) => alterarStatus(id, 'aprovado');
export const recusar = (id) => alterarStatus(id, 'recusado');

// Escuta INSERT e UPDATE. Retorna uma função para cancelar a inscrição —
// chame-a no unmount para não deixar listener pendurado.
export function assinar(onChange) {
  if (!supabase) return () => {};
  const canal = supabase
    .channel('solicitacoes-' + Math.random().toString(36).slice(2))
    .on('postgres_changes', { event: 'INSERT', schema: 'public', table: TABELA },
      p => onChange({ tipo: 'INSERT', row: p.new }))
    .on('postgres_changes', { event: 'UPDATE', schema: 'public', table: TABELA },
      p => onChange({ tipo: 'UPDATE', row: p.new }))
    .on('postgres_changes', { event: 'DELETE', schema: 'public', table: TABELA },
      p => onChange({ tipo: 'DELETE', row: p.old }))
    .subscribe();
  return () => { try { supabase.removeChannel(canal); } catch (e) {} };
}
