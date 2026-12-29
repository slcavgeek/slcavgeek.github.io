// Plen settings. Get these from Supabase → Project Settings → API.
// The "anon public" key is SAFE to be public (the security rules in setup.sql protect everything).
// NEVER put the "service_role" key here.
// Leave both empty to run Plen in demo mode (posts only saved in your own browser).
window.PLEN_CONFIG = {
  url: '',
  key: ''
};
