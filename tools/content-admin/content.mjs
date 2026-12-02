#!/usr/bin/env node
// Memorial Keeper content admin.
//
// The app bundles its Privacy Policy, Terms and Duas in assets/content/ and
// reads the live versions from Firestore (content/privacy, content/terms,
// duas/*). This script moves content between the two:
//
//   node content.mjs push [--dry-run] [--force] [--prune]
//       assets/content  ->  Firestore
//       --dry-run  only check the files (no credentials needed)
//       --force    overwrite a Firestore legal page that is newer than the file
//       --prune    delete Firestore Duas that are not in duas.json
//
//   node content.mjs pull
//       Firestore  ->  assets/content  (run before each app release, so the
//       offline copy matches what is live)
//
//   node content.mjs set-admin <email>      give a user the `admin` claim
//   node content.mjs remove-admin <email>
//
// Credentials: a Firebase service-account key (Console > Project settings >
// Service accounts > Generate new private key). Keep it out of the repo and
// point GOOGLE_APPLICATION_CREDENTIALS at it.

import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const PROJECT_ID = 'memorial-keeper';
const LEGAL_TYPES = ['privacy', 'terms'];
const DUA_FIELDS = [
  'titleEn', 'titleBn', 'category', 'arabic', 'transliteration',
  'translationEn', 'translationBn', 'reference', 'order',
];

const here = path.dirname(fileURLToPath(import.meta.url));
const CONTENT_DIR = path.resolve(here, '../../assets/content');
const legalFile = (type) => path.join(CONTENT_DIR, 'legal', `${type}.json`);
const DUAS_FILE = path.join(CONTENT_DIR, 'duas.json');

// ---------------------------------------------------------------- validation

function fail(message) {
  throw new Error(message);
}

function validateLegal(type, doc) {
  const where = `${type}.json`;
  const date = new Date(doc?.updatedAt);
  if (Number.isNaN(date.getTime())) fail(`${where}: "updatedAt" is not a valid ISO date`);
  const locales = doc.locales;
  if (!locales || typeof locales !== 'object' || !Object.keys(locales).length) {
    fail(`${where}: "locales" must have at least one language`);
  }
  for (const [code, loc] of Object.entries(locales)) {
    if (!loc?.title) fail(`${where}: ${code}.title is empty`);
    if (!Array.isArray(loc.sections) || !loc.sections.length) {
      fail(`${where}: ${code}.sections must be a non-empty list`);
    }
    loc.sections.forEach((s, i) => {
      if (!s?.title || !s?.body) fail(`${where}: ${code}.sections[${i}] needs a title and a body`);
    });
  }
  return { updatedAt: date, locales };
}

function validateDuas(list) {
  if (!Array.isArray(list) || !list.length) fail('duas.json: must be a non-empty list');
  const ids = new Set();
  for (const [i, d] of list.entries()) {
    const where = `duas.json[${i}]`;
    if (!d?.id || !/^[A-Za-z0-9_-]+$/.test(d.id)) fail(`${where}: "id" must be letters, digits, _ or -`);
    if (ids.has(d.id)) fail(`${where}: duplicate id "${d.id}"`);
    ids.add(d.id);
    if (!d.titleEn && !d.titleBn) fail(`${where}: needs titleEn or titleBn`);
    if (!d.arabic) fail(`${where}: "arabic" is empty`);
    if (d.order !== undefined && !Number.isInteger(d.order)) fail(`${where}: "order" must be an integer`);
  }
  return list;
}

async function readJson(file) {
  return JSON.parse(await readFile(file, 'utf8'));
}

async function writeJson(file, data) {
  await writeFile(file, `${JSON.stringify(data, null, 2)}\n`, 'utf8');
}

// ------------------------------------------------------------------ firebase

async function connect() {
  if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
    fail('Set GOOGLE_APPLICATION_CREDENTIALS to your service-account key file first.');
  }
  const { initializeApp, applicationDefault } = await import('firebase-admin/app');
  const { getFirestore, Timestamp } = await import('firebase-admin/firestore');
  const { getAuth } = await import('firebase-admin/auth');
  const app = initializeApp({ credential: applicationDefault(), projectId: PROJECT_ID });
  return { db: getFirestore(app), auth: getAuth(app), Timestamp };
}

// ------------------------------------------------------------------ commands

async function push({ dryRun, force, prune }) {
  const legal = {};
  for (const type of LEGAL_TYPES) legal[type] = validateLegal(type, await readJson(legalFile(type)));
  const duas = validateDuas(await readJson(DUAS_FILE));

  for (const [type, doc] of Object.entries(legal)) {
    console.log(`content/${type}: ${Object.keys(doc.locales).join(', ')}, updated ${doc.updatedAt.toISOString()}`);
  }
  console.log(`duas: ${duas.length} (${duas.map((d) => d.id).join(', ')})`);
  if (dryRun) {
    console.log('\nFiles are valid. Dry run: nothing was written.');
    return;
  }

  const { db, Timestamp } = await connect();

  for (const [type, doc] of Object.entries(legal)) {
    const ref = db.collection('content').doc(type);
    const live = await ref.get();
    const liveDate = live.exists ? live.get('updatedAt')?.toDate?.() : undefined;
    if (liveDate && liveDate > doc.updatedAt && !force) {
      console.warn(`! content/${type} in Firestore is newer (${liveDate.toISOString()}). ` +
        'Skipped; run "pull" first, or use --force to overwrite it.');
      continue;
    }
    await ref.set({ updatedAt: Timestamp.fromDate(doc.updatedAt), locales: doc.locales });
    console.log(`✓ content/${type}`);
  }

  const batch = db.batch();
  for (const d of duas) {
    const data = { published: d.published ?? true, updatedAt: Timestamp.now() };
    for (const f of DUA_FIELDS) if (d[f] !== undefined) data[f] = d[f];
    batch.set(db.collection('duas').doc(d.id), data, { merge: true });
  }
  if (prune) {
    const keep = new Set(duas.map((d) => d.id));
    const existing = await db.collection('duas').get();
    for (const doc of existing.docs) {
      if (!keep.has(doc.id)) {
        batch.delete(doc.ref);
        console.log(`- duas/${doc.id} (not in duas.json)`);
      }
    }
  }
  await batch.commit();
  console.log(`✓ duas (${duas.length})`);
}

async function pull() {
  const { db } = await connect();

  for (const type of LEGAL_TYPES) {
    const snap = await db.collection('content').doc(type).get();
    if (!snap.exists) {
      console.warn(`! content/${type} is not in Firestore; kept the bundled file.`);
      continue;
    }
    const data = snap.data();
    const doc = { updatedAt: data.updatedAt.toDate().toISOString(), locales: data.locales };
    validateLegal(type, doc);
    await writeJson(legalFile(type), doc);
    console.log(`✓ ${path.relative(process.cwd(), legalFile(type))}`);
  }

  const snap = await db.collection('duas').get();
  const duas = snap.docs
    .filter((doc) => doc.get('published') !== false)
    .map((doc) => {
      const out = { id: doc.id };
      for (const f of DUA_FIELDS) if (doc.get(f) !== undefined) out[f] = doc.get(f);
      return out;
    })
    .sort((a, b) => (a.order ?? 0) - (b.order ?? 0));
  if (!duas.length) {
    console.warn('! No published Duas in Firestore; kept the bundled file.');
    return;
  }
  validateDuas(duas);
  await writeJson(DUAS_FILE, duas);
  console.log(`✓ ${path.relative(process.cwd(), DUAS_FILE)} (${duas.length})`);
}

async function setAdmin(email, isAdmin) {
  if (!email) fail('Usage: node content.mjs set-admin <email>');
  const { auth } = await connect();
  const user = await auth.getUserByEmail(email);
  const claims = { ...(user.customClaims ?? {}) };
  if (isAdmin) claims.admin = true;
  else delete claims.admin;
  await auth.setCustomUserClaims(user.uid, claims);
  console.log(`✓ ${email} is ${isAdmin ? 'now an admin' : 'no longer an admin'}. ` +
    'They must sign out and in again (or refresh their ID token) for it to apply.');
}

// ---------------------------------------------------------------------- main

const [command, ...rest] = process.argv.slice(2);
const flags = new Set(rest.filter((a) => a.startsWith('--')));
const args = rest.filter((a) => !a.startsWith('--'));

try {
  switch (command) {
    case 'push':
      await push({ dryRun: flags.has('--dry-run'), force: flags.has('--force'), prune: flags.has('--prune') });
      break;
    case 'pull':
      await pull();
      break;
    case 'set-admin':
      await setAdmin(args[0], true);
      break;
    case 'remove-admin':
      await setAdmin(args[0], false);
      break;
    default:
      console.log('Usage: node content.mjs <push [--dry-run] [--force] [--prune] | pull | set-admin <email> | remove-admin <email>>');
      process.exitCode = command ? 1 : 0;
  }
} catch (error) {
  console.error(`✗ ${error.message}`);
  process.exitCode = 1;
}
