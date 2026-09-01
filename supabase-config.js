// Credenciais do Supabase — só chaves públicas. NUNCA a service_role
// nem a VAPID PRIVATE key aqui (essas ficam nos segredos da Edge Function).
window.TT18_SUPABASE = {
  url: 'https://eprqamxwiflsgnaomaxp.supabase.co',
  anonKey: 'sb_publishable_UhnMU8zfhuej2sNB1y6kOQ_0jKh-Vuq',

  // Chave VAPID PÚBLICA (gere o par com: npx web-push generate-vapid-keys)
  // A privada vai em: supabase secrets set VAPID_PRIVATE_KEY=...
  vapidPublicKey: 'BLerwrxgC2PZQswPu8G-jS9_MxaMj_FNDdjkfWo6DEVEmJpeUWA39fCTCPjUOlH4xxngp7rShd-VpSfDLvcU9C0'
};
