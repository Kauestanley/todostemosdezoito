/* Service Worker único do TT18: cache de casca + Web Push.
   Nunca crie um segundo SW — integre aqui.                    */
const VERSAO = 'tt18-v3';
const CASCA = [
  './', './index.html', './TODOS%20TEMOS%2018.dc.html', './manifest.json',
  './support.js', './supabase-config.js', './supabase-colecoes.js',
  './supabase-equipe.js', './supabase-solicitacoes.js', './push.js',
  './logo-mark.png', './logo-oficial.png', './logo-lockup.png', './logo-topo.png',
  './icon-192.png', './icon-512.png',
  './capa-mac.png', './capa-mobile.png', './sound-venda.mp3', './riser.mp3'
];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(VERSAO)
    .then(c => Promise.allSettled(CASCA.map(u => c.add(u))))
    .then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil(caches.keys()
    .then(ks => Promise.all(ks.filter(k => k !== VERSAO).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});

/* Rede primeiro para o app, cache como rede de segurança offline.
   Chamadas ao Supabase nunca passam pelo cache.                 */
self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  e.respondWith(
    fetch(req).then(res => {
      if (res && res.ok) {
        const copia = res.clone();
        caches.open(VERSAO).then(c => c.put(req, copia));
      }
      return res;
    }).catch(() => caches.match(req).then(r => r || caches.match('./index.html')))
  );
});

/* ---------- WEB PUSH ---------- */
self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (err) { d = { body: e.data && e.data.text() }; }
  const titulo = d.titulo || d.title || 'TODOS TEMOS 18';
  const opcoes = {
    body: d.corpo || d.body || '',
    icon: d.icon || './logo-mark.png',
    badge: './logo-mark.png',
    tag: d.tag || 'tt18',
    renotify: true,
    vibrate: [90, 60, 90, 60, 180],
    requireInteraction: d.tipo === 'venda',
    data: { url: d.url || './index.html', tipo: d.tipo || 'geral', ref: d.ref || null },
    actions: d.tipo === 'venda' ? [{ action: 'abrir', title: 'Ver venda' }] : []
  };
  e.waitUntil(self.registration.showNotification(titulo, opcoes));
});

self.addEventListener('notificationclick', e => {
  e.notification.close();
  const destino = new URL((e.notification.data && e.notification.data.url) || './index.html',
                          self.location.origin + self.location.pathname).href;
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(lista => {
    for (const c of lista) {
      if ('focus' in c) {
        c.postMessage({ tt18: 'abrir', data: e.notification.data });
        return c.focus();
      }
    }
    return self.clients.openWindow(destino);
  }));
});

/* Assinatura trocada pelo navegador: o app regrava no Supabase ao abrir. */
self.addEventListener('pushsubscriptionchange', e => {
  e.waitUntil(self.clients.matchAll({ includeUncontrolled: true })
    .then(l => l.forEach(c => c.postMessage({ tt18: 'resubscribe' }))));
});
