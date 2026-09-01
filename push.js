/* Web Push do TT18 — Push API + Notifications API + VAPID + Supabase.
   A chave privada VAPID vive só na Edge Function; aqui fica a pública. */

const CFG = (typeof window !== 'undefined' && window.TT18_SUPABASE) || {};

export const suportaPush = () =>
  'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;

export const ehStandalone = () =>
  window.matchMedia('(display-mode: standalone)').matches || window.navigator.standalone === true;

export const ehIOS = () =>
  /iPad|iPhone|iPod/.test(navigator.userAgent) ||
  (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

/* iOS só expõe Push dentro do PWA instalado na Tela de Início. */
export const precisaInstalar = () => ehIOS() && !ehStandalone();

export async function registrarSW() {
  if (!('serviceWorker' in navigator)) return null;
  try {
    const reg = await navigator.serviceWorker.register('sw.js', { scope: './' });
    await navigator.serviceWorker.ready;
    return reg;
  } catch (e) { console.warn('[tt18] service worker', e); return null; }
}

function b64ParaUint8(base64) {
  const pad = '='.repeat((4 - base64.length % 4) % 4);
  const b = (base64 + pad).replace(/-/g, '+').replace(/_/g, '/');
  const raw = atob(b);
  return Uint8Array.from([...raw].map(c => c.charCodeAt(0)));
}

function apelidoDoAparelho() {
  const ua = navigator.userAgent;
  if (/iPhone/.test(ua)) return 'iPhone';
  if (/iPad/.test(ua)) return 'iPad';
  if (/Android/.test(ua)) return 'Android';
  if (/Macintosh/.test(ua)) return 'Mac';
  if (/Windows/.test(ua)) return 'Windows';
  return 'Navegador';
}

/* Estado atual, sem nunca pedir permissão. */
export async function estadoPush() {
  if (!suportaPush()) return { suportado: false, ativo: false, permissao: 'unsupported' };
  const reg = await navigator.serviceWorker.getRegistration();
  const sub = reg ? await reg.pushManager.getSubscription() : null;
  return {
    suportado: true,
    permissao: Notification.permission,
    ativo: Notification.permission === 'granted' && !!sub,
    bloqueado: Notification.permission === 'denied',
    precisaInstalar: precisaInstalar()
  };
}

/* Pede permissão UMA vez e grava a assinatura deste aparelho. */
export async function ativarPush(supabase, userId) {
  if (!suportaPush()) throw new Error('Este navegador não suporta notificações.');
  if (precisaInstalar())
    throw new Error('No iPhone, adicione o site à Tela de Início antes de ativar (Compartilhar → Adicionar à Tela de Início).');
  if (Notification.permission === 'denied')
    throw new Error('Notificações bloqueadas. Libere nos ajustes do navegador e tente de novo.');

  if (Notification.permission === 'default') {
    const p = await Notification.requestPermission();
    if (p !== 'granted') throw new Error('Permissão não concedida.');
  }

  const chave = CFG.vapidPublicKey;
  if (!chave) throw new Error('Chave VAPID pública ausente em supabase-config.js.');

  const reg = (await navigator.serviceWorker.getRegistration()) || await registrarSW();
  let sub = await reg.pushManager.getSubscription();
  if (!sub) {
    sub = await reg.pushManager.subscribe({
      userVisibleOnly: true,
      applicationServerKey: b64ParaUint8(chave)
    });
  }
  await salvarAssinatura(supabase, userId, sub);
  return true;
}

async function salvarAssinatura(supabase, userId, sub) {
  if (!supabase || !userId) return;
  const j = sub.toJSON();
  const { error } = await supabase.from('push_subscriptions').upsert({
    user_id: userId,
    endpoint: sub.endpoint,
    p256dh: j.keys && j.keys.p256dh,
    auth: j.keys && j.keys.auth,
    aparelho: apelidoDoAparelho(),
    user_agent: navigator.userAgent.slice(0, 300),
    atualizado_em: new Date().toISOString()
  }, { onConflict: 'endpoint' });
  if (error) console.warn('[tt18] salvar push', error.message);
}

export async function desativarPush(supabase) {
  const reg = await navigator.serviceWorker.getRegistration();
  const sub = reg && await reg.pushManager.getSubscription();
  if (!sub) return true;
  const endpoint = sub.endpoint;
  try { await sub.unsubscribe(); } catch (e) {}
  if (supabase) await supabase.from('push_subscriptions').delete().eq('endpoint', endpoint);
  return true;
}

/* Chamado no boot: mantém a assinatura viva sem incomodar o usuário. */
export async function sincronizarPush(supabase, userId) {
  if (!suportaPush() || Notification.permission !== 'granted') return;
  const reg = (await navigator.serviceWorker.getRegistration()) || await registrarSW();
  if (!reg) return;
  let sub = await reg.pushManager.getSubscription();
  if (!sub && CFG.vapidPublicKey) {
    try {
      sub = await reg.pushManager.subscribe({
        userVisibleOnly: true, applicationServerKey: b64ParaUint8(CFG.vapidPublicKey)
      });
    } catch (e) { return; }
  }
  if (sub) await salvarAssinatura(supabase, userId, sub);
}
