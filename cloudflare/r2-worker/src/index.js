/**
 * Memorial Keeper storage Worker.
 *
 * The app sends its Firebase ID token; the Worker verifies it and only lets a
 * user write or delete objects under `<KEY_PREFIX>/users/<their uid>/`.
 * R2 is accessed through the BUCKET binding, so no R2 keys ever ship in the app.
 *
 *   PUT    /objects/<key>   body = file bytes, Content-Type = image/*
 *   DELETE /objects/<key>
 *   DELETE /users/me        delete every object in the caller's folder
 *                           (used when the user deletes their account)
 */

const JWKS_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const ALLOWED_TYPES = new Set(['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic']);
const KEY_PATTERN = /^[A-Za-z0-9._\-\/]+$/;

export default {
  async fetch(request, env) {
    try {
      return await handle(request, env);
    } catch (err) {
      if (err instanceof HttpError) return json({ error: err.message }, err.status);
      console.error(err);
      return json({ error: 'Internal error' }, 500);
    }
  },
};

async function handle(request, env) {
  const url = new URL(request.url);

  if (url.pathname === '/users/me') {
    if (request.method !== 'DELETE') throw new HttpError(405, 'Method not allowed');
    const uid = await verifyFirebaseToken(request, env);
    const deleted = await deleteFolder(env, `${env.KEY_PREFIX}/users/${uid}/`);
    return json({ deleted }, 200);
  }

  if (!url.pathname.startsWith('/objects/')) throw new HttpError(404, 'Not found');

  const key = decodeURIComponent(url.pathname.slice('/objects/'.length));
  if (!key || key.includes('..') || !KEY_PATTERN.test(key)) {
    throw new HttpError(400, 'Invalid key');
  }

  const uid = await verifyFirebaseToken(request, env);
  if (!key.startsWith(`${env.KEY_PREFIX}/users/${uid}/`)) {
    throw new HttpError(403, 'Key outside your folder');
  }

  switch (request.method) {
    case 'PUT': {
      const contentType = (request.headers.get('Content-Type') || '').split(';')[0].trim();
      if (!ALLOWED_TYPES.has(contentType)) throw new HttpError(415, 'Only images are allowed');
      const max = Number(env.MAX_UPLOAD_BYTES);
      const length = Number(request.headers.get('Content-Length') || 0);
      if (!length || length > max) throw new HttpError(413, 'File too large or empty');

      const body = await request.arrayBuffer();
      if (body.byteLength > max) throw new HttpError(413, 'File too large');
      await env.BUCKET.put(key, body, { httpMetadata: { contentType } });
      return json({ key, size: body.byteLength, contentType }, 200);
    }
    case 'DELETE':
      await env.BUCKET.delete(key);
      return json({ key, deleted: true }, 200);
    default:
      throw new HttpError(405, 'Method not allowed');
  }
}

/** Deletes every object under [prefix] (R2 lists and deletes up to 1000 at a time). */
async function deleteFolder(env, prefix) {
  let deleted = 0;
  let cursor;
  do {
    const page = await env.BUCKET.list({ prefix, cursor, limit: 1000 });
    const keys = page.objects.map((o) => o.key);
    if (keys.length) {
      await env.BUCKET.delete(keys);
      deleted += keys.length;
    }
    cursor = page.truncated ? page.cursor : undefined;
  } while (cursor);
  return deleted;
}

// --- Firebase ID token verification (RS256, Google securetoken keys) --------

let jwksCache = { keys: null, expires: 0 };

async function getJwks() {
  if (jwksCache.keys && Date.now() < jwksCache.expires) return jwksCache.keys;
  const res = await fetch(JWKS_URL);
  if (!res.ok) throw new Error(`JWKS fetch failed: ${res.status}`);
  const maxAge = Number(/max-age=(\d+)/.exec(res.headers.get('Cache-Control') || '')?.[1] || 3600);
  const { keys } = await res.json();
  jwksCache = { keys, expires: Date.now() + maxAge * 1000 };
  return keys;
}

async function verifyFirebaseToken(request, env) {
  const auth = request.headers.get('Authorization') || '';
  const token = auth.startsWith('Bearer ') ? auth.slice(7) : '';
  const parts = token.split('.');
  if (parts.length !== 3) throw new HttpError(401, 'Missing token');

  let header, payload;
  try {
    header = JSON.parse(b64urlText(parts[0]));
    payload = JSON.parse(b64urlText(parts[1]));
  } catch {
    throw new HttpError(401, 'Malformed token');
  }
  if (header.alg !== 'RS256' || !header.kid) throw new HttpError(401, 'Bad token header');

  const jwk = (await getJwks()).find((k) => k.kid === header.kid);
  if (!jwk) throw new HttpError(401, 'Unknown signing key');

  const cryptoKey = await crypto.subtle.importKey(
    'jwk', jwk, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify'],
  );
  const valid = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5', cryptoKey, b64urlBytes(parts[2]),
    new TextEncoder().encode(`${parts[0]}.${parts[1]}`),
  );
  if (!valid) throw new HttpError(401, 'Invalid signature');

  const now = Math.floor(Date.now() / 1000);
  const project = env.FIREBASE_PROJECT_ID;
  if (payload.aud !== project) throw new HttpError(401, 'Wrong audience');
  if (payload.iss !== `https://securetoken.google.com/${project}`) throw new HttpError(401, 'Wrong issuer');
  if (!(payload.exp > now - 60)) throw new HttpError(401, 'Token expired');
  if (!(payload.iat <= now + 60)) throw new HttpError(401, 'Token issued in the future');
  if (typeof payload.sub !== 'string' || !payload.sub) throw new HttpError(401, 'No subject');
  return payload.sub;
}

// --- helpers ----------------------------------------------------------------

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function json(data, status) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

function b64urlBytes(s) {
  const b64 = s.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - (s.length % 4)) % 4);
  return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
}

function b64urlText(s) {
  return new TextDecoder().decode(b64urlBytes(s));
}
