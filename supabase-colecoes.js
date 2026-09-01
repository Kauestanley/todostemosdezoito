// Sincroniza as coleções do app (leads, vendas, produtos, treinos, despesas,
// membros, acessos pendentes, notificações, meta) via Supabase + Realtime.
// Uma linha por coleção na tabela public.colecoes; escrita por coleção, para que
// editar um lead não sobrescreva uma venda.
import { supabase, configurado } from './supabase-solicitacoes.js';

export { supabase, configurado };
export const TABELA = 'colecoes';
export const CHAVES = ['leads','sales','produtos','treinos','despesas','members','pending','notifs','goal'];

export async function carregarTudo() {
  if (!supabase) return { dados: null, error: new Error('Supabase não configurado.') };
  const { data, error } = await supabase.from(TABELA).select('chave, dados, updated_at');
  if (error) return { dados: null, error };
  const out = {};
  (data || []).forEach(r => { out[r.chave] = r.dados; });
  return { dados: out, error: null };
}

export async function salvar(chave, dados, autor) {
  if (!supabase) return { error: new Error('Supabase não configurado.') };
  const { error } = await supabase.from(TABELA).upsert({
    chave,
    dados,
    atualizado_por: autor || null,
    updated_at: new Date().toISOString()
  }, { onConflict: 'chave' });
  return { error };
}

// Escuta mudanças em qualquer coleção. Retorna a função de cancelamento.
export function assinarColecoes(onChange) {
  if (!supabase) return () => {};
  const canal = supabase
    .channel('colecoes-' + Math.random().toString(36).slice(2))
    .on('postgres_changes', { event: '*', schema: 'public', table: TABELA },
      p => { const r = p.new || p.old; if (r) onChange(r.chave, r.dados, r.atualizado_por); })
    .subscribe(st => {
      if (st === 'CHANNEL_ERROR' || st === 'TIMED_OUT')
        console.warn('[tt18] Realtime de colecoes falhou (' + st + ').');
    });
  return () => { try { supabase.removeChannel(canal); } catch (e) {} };
}
