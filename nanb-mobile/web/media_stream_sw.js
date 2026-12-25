'use strict';

// Progressive playback of large (chunked, end-to-end encrypted) videos.
//
// A <video> pointed at /__stream/<id>/video.mp4 makes ordinary Range requests.
// This worker holds NO data and NO keys: it forwards each request to the page
// that owns the stream (over a MessageChannel); the page fetches, decrypts and
// verifies the needed chunk and answers with the bytes, which are returned as a
// 206. Nothing is cached here, and the page alone decides what is served.

const STREAM_PATH = /^\/__stream\/[0-9a-f]{8,64}\/video\.mp4$/;
const ASK_TIMEOUT_MS = 90000;

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  if (url.origin !== self.location.origin || !STREAM_PATH.test(url.pathname)) {
    return; // everything else goes straight to the network
  }
  event.respondWith(serve(event, url.pathname.split('/')[2]));
});

async function pageFor(event) {
  const byId = event.clientId ? await self.clients.get(event.clientId) : null;
  if (byId) return byId;
  const all = await self.clients.matchAll({ type: 'window' });
  return all[0] || null;
}

function ask(client, message) {
  return new Promise((resolve) => {
    const channel = new MessageChannel();
    const timer = setTimeout(() => resolve(null), ASK_TIMEOUT_MS);
    channel.port1.onmessage = (e) => {
      clearTimeout(timer);
      resolve(e.data);
    };
    client.postMessage(message, [channel.port2]);
  });
}

async function serve(event, id) {
  const client = await pageFor(event);
  if (!client) return new Response('no page', { status: 503 });
  const range = event.request.headers.get('range');
  const reply = await ask(client, { type: 'nanb-stream-range', id, range });
  if (!reply || reply.error) {
    return new Response('unavailable', { status: 502 });
  }
  if (reply.unsatisfiable) {
    return new Response(null, {
      status: 416,
      headers: { 'Content-Range': 'bytes */' + reply.total },
    });
  }
  return new Response(reply.data, {
    status: 206,
    headers: {
      'Content-Type': reply.mime,
      'Accept-Ranges': 'bytes',
      'Content-Length': String(reply.data.byteLength),
      'Content-Range': 'bytes ' + reply.start + '-' + reply.end + '/' + reply.total,
      'Cache-Control': 'no-store',
    },
  });
}
