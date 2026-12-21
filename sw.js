/* GoodHunt: service worker para a app abrir sem rede.

   - A página (index.html) vem sempre da rede primeiro. Só se a rede falhar é que se usa a
     cópia guardada. Assim a app nunca fica presa numa versão antiga e o aviso
     "Há uma versão nova" continua a funcionar.
   - Leaflet (e o leaflet-rotate), Supabase JS, letra e ícones: guardados na primeira vez, servidos da cópia e
     renovados em segundo plano.
   - Mosaicos do mapa (OpenStreetMap): só os que o telemóvel já mostrou. Nunca se descarregam
     zonas por antecipação: as regras do OpenStreetMap proíbem-no e isso revelaria onde ficam
     os postos seguintes. Um mosaico guardado é usado durante 7 dias; depois pede-se de novo e
     a cópia só serve se não houver rede.
   - Pedidos ao Supabase e o pedido da versão (?v=) passam direto, sem cache. */

const APP = "goodhunt-app-v1";
const TILES = "goodhunt-tiles-v1";
const TILE_MAX = 1500;                 // mosaicos guardados, no máximo (cerca de 30 MB)
const TILE_AGE = 7 * 24 * 3600 * 1000; // 7 dias
const CORE = [
  "./",
  "manifest.webmanifest",
  "icons/logo.webp",
  "icons/favicon.svg",
  "icons/favicon-32.png",
  "icons/apple-touch-icon.png",
  "icons/icon-192.png",
  "https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.css",
  "https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.js",
  "https://cdn.jsdelivr.net/npm/leaflet-rotate@0.6.2/dist/leaflet-rotate.js",
  "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.js"
];

self.addEventListener("install", e => {
  // Cada ficheiro à parte: se um falhar, os outros ficam guardados na mesma
  e.waitUntil(caches.open(APP).then(c => Promise.all(CORE.map(u => c.add(new Request(u, { cache: "reload" })).catch(() => {})))));
  self.skipWaiting();
});

self.addEventListener("activate", e => {
  e.waitUntil((async () => {
    for (const k of await caches.keys()) if (k !== APP && k !== TILES) await caches.delete(k);
    await self.clients.claim();
  })());
});

self.addEventListener("fetch", e => {
  const req = e.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  if (url.hostname.endsWith(".supabase.co")) return;
  if (url.hostname === "tile.openstreetmap.org") return e.respondWith(tile(req));
  if (req.mode === "navigate") return e.respondWith(page(req));
  if (url.origin === location.origin) {
    if (url.searchParams.has("v")) return;   // verificação de versão nova: sempre da rede
    return e.respondWith(asset(req));
  }
  if (/^(cdnjs\.cloudflare\.com|cdn\.jsdelivr\.net|fonts\.googleapis\.com|fonts\.gstatic\.com)$/.test(url.hostname)) return e.respondWith(asset(req));
});

// Página: rede primeiro; guarda a última que chegou para abrir sem rede
async function page(req){
  const c = await caches.open(APP);
  try {
    const r = await fetch(req);
    if (r.ok) c.put("./", r.clone());
    return r;
  } catch (err) {
    return (await c.match("./")) || (await c.match(req)) || Response.error();
  }
}

// Ficheiros fixos: cópia guardada já, renovada em segundo plano
async function asset(req){
  const c = await caches.open(APP);
  const hit = await c.match(req, { ignoreVary: true });
  const net = fetch(req).then(r => { if (r.ok || r.type === "opaque") c.put(req, r.clone()); return r; });
  if (hit) { net.catch(() => {}); return hit; }
  return net.catch(() => Response.error());
}

// Mosaicos: cópia com menos de 7 dias; mais velha, pede de novo e usa a cópia só sem rede
async function tile(req){
  const c = await caches.open(TILES);
  const hit = await c.match(req);
  const age = hit ? Date.now() - Number(hit.headers.get("x-gh-saved") || 0) : Infinity;
  if (hit && age < TILE_AGE) return hit;
  try {
    const r = await fetch(req);
    if (r.ok) {
      const h = new Headers(r.headers); h.set("x-gh-saved", String(Date.now()));
      const body = await r.clone().blob();
      await c.put(req, new Response(body, { status: r.status, statusText: r.statusText, headers: h }));
      trim(c);
    }
    return r;
  } catch (err) {
    return hit || Response.error();
  }
}
let trimming = false;
async function trim(c){
  if (trimming) return; trimming = true;
  try { const keys = await c.keys(); for (let i = 0; i < keys.length - TILE_MAX; i++) await c.delete(keys[i]); }
  finally { trimming = false; }
}
