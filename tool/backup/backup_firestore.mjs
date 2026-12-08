import fs from 'node:fs';
import path from 'node:path';
import admin from 'firebase-admin';

const DEFAULT_BACKUP_ROOT = 'C:\\dev\\backups\\bible_study';
const CAPE_TOWN_OFFSET_MS = 2 * 60 * 60 * 1000;

function formatCapeTownDate(date) {
  const sast = new Date(date.getTime() + CAPE_TOWN_OFFSET_MS);
  const year = String(sast.getUTCFullYear()).padStart(4, '0');
  const month = String(sast.getUTCMonth() + 1).padStart(2, '0');
  const day = String(sast.getUTCDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

function serializeValue(value) {
  if (value === null || value === undefined) {
    return null;
  }
  if (value instanceof admin.firestore.Timestamp) {
    return { _type: 'timestamp', iso: value.toDate().toISOString() };
  }
  if (value instanceof admin.firestore.GeoPoint) {
    return {
      _type: 'geopoint',
      latitude: value.latitude,
      longitude: value.longitude,
    };
  }
  if (value instanceof admin.firestore.DocumentReference) {
    return { _type: 'reference', path: value.path };
  }
  if (Buffer.isBuffer(value) || value instanceof Uint8Array) {
    return { _type: 'bytes', base64: Buffer.from(value).toString('base64') };
  }
  if (Array.isArray(value)) {
    return value.map(serializeValue);
  }
  if (typeof value === 'object') {
    const result = {};
    for (const key of Object.keys(value).sort()) {
      result[key] = serializeValue(value[key]);
    }
    return result;
  }
  return value;
}

async function exportCollection(collectionRef) {
  const snapshot = await collectionRef.get();
  const docs = {};

  for (const docSnap of snapshot.docs) {
    const entry = {
      data: serializeValue(docSnap.data()),
    };

    const subcollections = await docSnap.ref.listCollections();
    if (subcollections.length > 0) {
      entry.subcollections = {};
      for (const subCol of subcollections) {
        entry.subcollections[subCol.id] = await exportCollection(subCol);
      }
    }

    docs[docSnap.id] = entry;
  }

  return docs;
}

async function main() {
  const credentialsPath = process.env.GOOGLE_APPLICATION_CREDENTIALS?.trim();
  if (!credentialsPath) {
    console.error(
      'ERROR: GOOGLE_APPLICATION_CREDENTIALS is not set.\n' +
        'Set it to your service account key file outside the repo, for example:\n' +
        '  $env:GOOGLE_APPLICATION_CREDENTIALS = "C:\\Users\\User\\keys\\bible-study-john-backup.json"',
    );
    process.exit(1);
  }

  if (!fs.existsSync(credentialsPath)) {
    console.error(
      'ERROR: The file pointed to by GOOGLE_APPLICATION_CREDENTIALS does not exist.',
    );
    process.exit(1);
  }

  admin.initializeApp({
    credential: admin.credential.applicationDefault(),
  });

  const db = admin.firestore();
  const now = new Date();
  const dateFolder = formatCapeTownDate(now);
  const backupRoot = process.env.BACKUP_ROOT?.trim() || DEFAULT_BACKUP_ROOT;
  const outputDir = path.join(backupRoot, dateFolder);

  fs.mkdirSync(outputDir, { recursive: true });

  const collections = await db.listCollections();
  const summary = {
    backedUpAtUtc: now.toISOString(),
    capeTownDate: dateFolder,
    collections: {},
  };

  for (const colRef of collections) {
    const exported = await exportCollection(colRef);
    const docCount = Object.keys(exported).length;
    const outFile = path.join(outputDir, `${colRef.id}.json`);
    fs.writeFileSync(outFile, `${JSON.stringify(exported, null, 2)}\n`, 'utf8');
    summary.collections[colRef.id] = docCount;
    console.log(`Backed up ${colRef.id}: ${docCount} document(s)`);
  }

  const manifestFile = path.join(outputDir, 'manifest.json');
  fs.writeFileSync(manifestFile, `${JSON.stringify(summary, null, 2)}\n`, 'utf8');
  console.log(`Backup complete: ${outputDir}`);
}

main().catch((error) => {
  console.error('Firestore backup failed:', error?.message || error);
  process.exit(1);
});
