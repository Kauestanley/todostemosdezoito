// Perfis, equipe e notificações — tudo no banco, entregue por Realtime.
// O cargo vem SEMPRE daqui (tabela profiles), nunca do frontend.
import { supabase, configurado, traduzErro } from './supabase-solicitacoes.js';

export { supabase, configurado, traduzErro };

// ---------- PERFIL ----------
export async function meuPerfil() {
  if (!supabase) return { perfil: null, error: new Error('Servidor não configurado.') };
  const { data: s } = await supabase.auth.getSession();
  const user = s && s.session && s.session.user;
  if (!user) return { perfil: null, error: null };
  const { data, error } = await supabase
    .from('profiles').select('*').eq('id', user.id).maybeSingle();
  if (error) return { perfil: null, error };
  return { perfil: data, error: null };
}

export async function salvarNome(nome) {
  if (!supabase) return { error: new Error('Servidor não configurado.') };
  const { data: s } = await supabase.auth.getSession();
  const user = s && s.session && s.session.user;
  if (!user) return { error: new Error('Sessão expirada.') };
  const { error } = await supabase.from('profiles')
    .update({ nome, updated_at: new Date().toISOString() }).eq('id', user.id);
  return { error };
}

// ---------- EQUIPE (admin) ----------
// Fonte da verdade são os PERFIS: todo mundo que entrou no app tem um.
// A tabela equipe só complementa (convites feitos antes do primeiro login).
export async function listarEquipe() {
  if (!supabase) return { data: [], error: new Error('Servidor não configurado.') };
  const [p, e] = await Promise.all([
    supabase.from('profiles').select('id, email, nome, cargo, ativo, created_at').order('created_at'),
    supabase.from('equipe').select('*').order('created_at')
  ]);
  if (p.error && e.error) return { data: [], error: p.error };
  const mapa = {};
  (e.data || []).forEach(m => { if (m.email) mapa[m.email.toLowerCase()] = m; });
  (p.data || []).forEach(m => {
    const k = String(m.email || '').toLowerCase();
    const antes = mapa[k] || {};
    mapa[k] = {
      email: k,
      nome: m.nome || antes.nome || k.split('@')[0],
      cargo: m.cargo || antes.cargo || 'vendedor',
      ativo: m.ativo !== false,
      user_id: m.id,
      registrado: true,
      created_at: m.created_at || antes.created_at
    };
  });
  const data = Object.keys(mapa).map(k => mapa[k])
    .sort((a, b) => String(a.created_at || '').localeCompare(String(b.created_at || '')));
  return { data, error: null };
}

export async function addMembro({ email, nome, cargo, autor }) {
  if (!supabase) return { error: new Error('Servidor não configurado.') };
  const { error } = await supabase.from('equipe').upsert({
    email: String(email).trim().toLowerCase(),
    nome: nome || '',
    cargo: cargo || 'vendedor',
    ativo: true,
    criado_por: autor || null
  }, { onConflict: 'email' });
  return { error };
}

// Cargo/ativo valem no PERFIL (é o que o RLS lê). A tabela equipe
// é atualizada junto para os convites ainda não usados.
export async function atualizarMembro(email, patch) {
  if (!supabase) return { error: new Error('Servidor não configurado.') };
  const e = String(email).trim().toLowerCase();
  const p = await supabase.from('profiles').update(patch).eq('email', e);
  await supabase.from('equipe').update(patch).eq('email', e);
  return { error: p.error };
}

export async function removerMembro(email) {
  if (!supabase) return { error: new Error('Servidor não configurado.') };
  const e = String(email).trim().toLowerCase();
  await supabase.from('equipe').delete().eq('email', e);
  // sem poder apagar de auth.users pelo frontend, desativa o perfil:
  // esta_ativo() no banco corta o acesso na hora, em qualquer aparelho.
  const p = await supabase.from('profiles').update({ ativo: false }).eq('email', e);
  return { error: p.error };
}

export function assinarEquipe(onChange) {
  if (!supabase) return () => {};
  // escuta as DUAS tabelas: perfil novo (quem acabou de entrar) e convite.
  const canal = supabase.channel('equipe-' + Math.random().toString(36).slice(2))
    .on('postgres_changes', { event: '*', schema: 'public', table: 'profiles' }, () => onChange())
    .on('postgres_changes', { event: '*', schema: 'public', table: 'equipe' }, () => onChange())
    .on('postgres_changes', { event: '*', schema: 'public', table: 'profiles' }, () => onChange())
    .subscribe();
  return () => { try { supabase.removeChannel(canal); } catch (e) {} };
}

// Vigia a própria conta: se o perfil for apagado ou desativado no Supabase,
// o app derruba a sessão na hora, em qualquer aparelho.
export function vigiarMinhaConta(userId, onPerdaDeAcesso) {
  if (!supabase || !userId) return () => {};
  const conferir = async () => {
    const { data, error } = await supabase
      .from('profiles').select('id,cargo,ativo').eq('id', userId).maybeSingle();
    if (error) return;                     // falha de rede não derruba ninguém
    if (!data) { onPerdaDeAcesso('removida'); return; }
    if (!data.ativo) onPerdaDeAcesso('desativada');
  };
  const canal = supabase.channel('minha-conta-' + userId)
    .on('postgres_changes',
      { event: '*', schema: 'public', table: 'profiles', filter: 'id=eq.' + userId },
      p => { if (p.eventType === 'DELETE') onPerdaDeAcesso('removida'); else conferir(); })
    .subscribe();
  const aoVoltar = () => { if (document.visibilityState === 'visible') conferir(); };
  document.addEventListener('visibilitychange', aoVoltar);
  conferir();
  return () => {
    document.removeEventListener('visibilitychange', aoVoltar);
    try { supabase.removeChannel(canal); } catch (e) {}
  };
}

// ---------- NOTIFICAÇÕES ----------
export async function listarNotificacoes() {
  if (!supabase) return { data: [], lidas: {}, error: new Error('Servidor não configurado.') };
  const { data: s } = await supabase.auth.getSession();
  const user = s && s.session && s.session.user;
  const { data, error } = await supabase
    .from('notificacoes').select('*').order('created_at', { ascending: false }).limit(120);
  if (error) return { data: [], lidas: {}, error };
  let lidas = {};
  if (user) {
    const r = await supabase.from('notificacoes_lidas').select('notificacao_id').eq('user_id', user.id);
    (r.data || []).forEach(x => { lidas[x.notificacao_id] = true; });
  }
  return { data: data || [], lidas, error: null };
}

// tipo: venda | venda_cancelada | lead | lead_atualizado | cliente | crm |
//       vendedor | gerente | status | meta | acesso | importacao | geral
export async function notificar({ tipo, titulo, descricao, registroId, destinatario, autorNome }) {
  if (!supabase) return { error: new Error('Servidor não configurado.') };
  const { data: s } = await supabase.auth.getSession();
  const user = s && s.session && s.session.user;
  if (!user) return { error: new Error('Sessão expirada.') };
  const { error } = await supabase.from('notificacoes').insert({
    tipo: tipo || 'geral',
    titulo,
    descricao: descricao || '',
    autor_id: user.id,
    autor_email: user.email,
    autor_nome: autorNome || user.email,
    registro_id: registroId ? String(registroId) : null,
    destinatario: destinatario || 'todos'
  });
  if (error) console.warn('[tt18] notificação não gravada:', error.message);
  return { error };
}

export async function marcarLida(id) {
  if (!supabase) return;
  const { data: s } = await supabase.auth.getSession();
  const user = s && s.session && s.session.user;
  if (!user) return;
  await supabase.from('notificacoes_lidas')
    .upsert({ notificacao_id: id, user_id: user.id }, { onConflict: 'notificacao_id,user_id' });
}

export async function marcarTodasLidas(ids) {
  if (!supabase || !ids || !ids.length) return;
  const { data: s } = await supabase.auth.getSession();
  const user = s && s.session && s.session.user;
  if (!user) return;
  await supabase.from('notificacoes_lidas')
    .upsert(ids.map(id => ({ notificacao_id: id, user_id: user.id })), { onConflict: 'notificacao_id,user_id' });
}

export function assinarNotificacoes(onNova) {
  if (!supabase) return () => {};
  const canal = supabase.channel('notif-' + Math.random().toString(36).slice(2))
    .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'notificacoes' },
      p => onNova(p.new))
    .subscribe(st => {
      if (st === 'SUBSCRIBED') console.info('[tt18] notificações ao vivo');
      if (st === 'CHANNEL_ERROR' || st === 'TIMED_OUT')
        console.warn('[tt18] Realtime de notificacoes falhou (' + st + '). Confira se a tabela está na publicação supabase_realtime.');
    });
  return () => { try { supabase.removeChannel(canal); } catch (e) {} };
}
