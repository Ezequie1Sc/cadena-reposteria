// El panel mantiene la sesión en memoria. Nunca enviar códigos a otro origen.
const params = new URLSearchParams(location.search);
history.replaceState(null, '', location.pathname);
const state = params.get('state');
if (state && /^[A-Za-z0-9_-]{43}$/.test(state) && params.getAll('state').length === 1) {
  const channel = new BroadcastChannel('dg-mp-' + state);
  const code = !params.has('error') && params.getAll('code').length === 1 ? params.get('code') : null;
  channel.postMessage({ state, code });
  channel.close();
  window.close();
}
