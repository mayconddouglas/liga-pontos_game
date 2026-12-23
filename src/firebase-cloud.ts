import { initializeApp } from 'firebase/app';
import {
  getAuth,
  GoogleAuthProvider,
  onAuthStateChanged,
  signInWithPopup,
  signOut,
  type User,
} from 'firebase/auth';
import {
  getFirestore,
  doc,
  getDoc,
  getDocs,
  getDocFromServer,
  setDoc,
  deleteDoc,
  collection,
  query,
  orderBy,
  limit,
  serverTimestamp,
} from 'firebase/firestore';
import firebaseConfig from '../firebase-applet-config.json';

enum OperationType {
  CREATE = 'create',
  UPDATE = 'update',
  DELETE = 'delete',
  LIST = 'list',
  GET = 'get',
  WRITE = 'write',
}

interface FirestoreErrorInfo {
  error: string;
  operationType: OperationType;
  path: string | null;
  authInfo: {
    userId?: string | null;
    email?: string | null;
    emailVerified?: boolean | null;
    isAnonymous?: boolean | null;
    tenantId?: string | null;
    providerInfo?: {
      providerId?: string | null;
      email?: string | null;
    }[];
  };
}

const app = initializeApp(firebaseConfig);
const db = getFirestore(app, firebaseConfig.firestoreDatabaseId);
const auth = getAuth(app);
const googleProvider = new GoogleAuthProvider();

function handleFirestoreError(
  error: unknown,
  operationType: OperationType,
  path: string | null,
): never {
  const errInfo: FirestoreErrorInfo = {
    error: error instanceof Error ? error.message : String(error),
    authInfo: {
      userId: auth.currentUser?.uid,
      email: auth.currentUser?.email,
      emailVerified: auth.currentUser?.emailVerified,
      isAnonymous: auth.currentUser?.isAnonymous,
      tenantId: auth.currentUser?.tenantId,
      providerInfo:
        auth.currentUser?.providerData?.map((provider) => ({
          providerId: provider.providerId,
          email: provider.email,
        })) || [],
    },
    operationType,
    path,
  };
  console.error('Firestore Error: ', JSON.stringify(errInfo));
  throw new Error(JSON.stringify(errInfo));
}

async function testConnection() {
  try {
    await getDocFromServer(doc(db, 'test', 'connection'));
  } catch (error) {
    if (error instanceof Error && error.message.includes('the client is offline')) {
      console.error('Please check your Firebase configuration.');
    }
  }
}

if (typeof window !== 'undefined') {
  testConnection();
}

const MAX_TS = 9999999999999;

function clampInt(value: unknown, min: number, max: number, fallback: number): number {
  const n = Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.min(max, Math.max(min, Math.floor(n)));
}

function clampNum(value: unknown, min: number, max: number, fallback: number): number {
  const n = Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.min(max, Math.max(min, n));
}

function sanitizeWal(raw: Record<string, unknown> | null | undefined) {
  return {
    c: clampInt(raw?.c, 0, 9999999, 0),
    t: clampInt(raw?.t, 0, 9999999, 0),
    f: clampInt(raw?.f, 0, 9999999, 0),
  };
}

const VALID_PAL = new Set(['arc', 'neon', 'past', 'fire', 'ice', 'gb']);
const VALID_BLK = new Set(['cls', 'rnd', 'gem', 'pix', 'glo']);
const VALID_TRL = new Set(['ene', 'bub', 'str', 'rbw', 'zap']);
const VALID_OWN = new Set([
  'p:neon', 'p:past', 'p:fire', 'p:ice', 'p:gb',
  'b:rnd', 'b:gem', 'b:pix', 'b:glo',
  't:bub', 't:str', 't:rbw', 't:zap',
]);
const VALID_ACH = new Set([
  'f1', 'l10', 'w1', 'w2', 'w3', 's10', 's30', 'b3', 'd1', 'st3', 'st7', 'c1',
  'r5', 'r10', 'rp1k',
]);

function sanitizeCfg(raw: Record<string, unknown> | null | undefined) {
  const out: Record<string, number | boolean | string | string[]> = {
    mv: clampNum(raw?.mv, 0, 100, 70),
    sv: clampNum(raw?.sv, 0, 100, 70),
    vib: Boolean(raw?.vib),
    anim: raw?.anim !== false,
    blind: Boolean(raw?.blind),
    vp: clampInt(raw?.vp, 1, 3, 2),
  };
  if (typeof raw?.sawR === 'boolean') out.sawR = raw.sawR;
  if (typeof raw?.sawW === 'boolean') out.sawW = raw.sawW;
  if (typeof raw?.pal === 'string' && VALID_PAL.has(raw.pal)) out.pal = raw.pal;
  if (typeof raw?.blk === 'string' && VALID_BLK.has(raw.blk)) out.blk = raw.blk;
  if (typeof raw?.trl === 'string' && VALID_TRL.has(raw.trl)) out.trl = raw.trl;
  if (Array.isArray(raw?.own)) {
    const dedup: string[] = [];
    for (const item of raw.own) {
      if (dedup.length >= 30) break;
      if (typeof item === 'string' && VALID_OWN.has(item) && !dedup.includes(item)) {
        dedup.push(item);
      }
    }
    out.own = dedup;
  }
  if (typeof raw?.day === 'string' && /^(\d{4}-\d{2}-\d{2})?$/.test(raw.day)) out.day = raw.day;
  if (raw?.str !== undefined) out.str = clampInt(raw.str, 0, 10000, 0);
  if (raw?.bstr !== undefined) out.bstr = clampInt(raw.bstr, 0, 10000, 0);
  if (raw?.dcnt !== undefined) out.dcnt = clampInt(raw.dcnt, 0, 10000, 0);
  if (Array.isArray(raw?.ach)) {
    const dedup: string[] = [];
    for (const item of raw.ach) {
      if (dedup.length >= 30) break;
      if (typeof item === 'string' && VALID_ACH.has(item) && !dedup.includes(item)) {
        dedup.push(item);
      }
    }
    out.ach = dedup;
  }
  return out;
}

function sanitizeStars(raw: Record<string, unknown> | null | undefined) {
  const out: Record<string, number> = {};
  if (!raw || typeof raw !== 'object') return out;
  let count = 0;
  for (const [k, v] of Object.entries(raw)) {
    if (count >= 5000) break;
    if (!/^\d{1,5}$/.test(k)) continue;
    const stars = clampInt(v, 1, 3, 0);
    if (stars >= 1 && stars <= 3) {
      out[k] = stars;
      count++;
    }
  }
  return out;
}

function sanitizeCard(raw: unknown) {
  const arr = Array.isArray(raw) ? raw : [];
  return [0, 1, 2].map((i) => {
    const slot = arr[i];
    if (!slot || typeof slot !== 'object') return null;
    const s = slot as Record<string, unknown>;
    return {
      b: clampInt(s.b, 1, 99999, 1),
      h: clampInt(s.h, 0, 9999, 0),
      w: sanitizeWal(s.w as Record<string, unknown> | undefined),
      s: sanitizeStars(s.s as Record<string, unknown> | undefined),
      d: clampNum(s.d, 0, MAX_TS, 0),
    };
  });
}

export interface SavePayload {
  t: number;
  slot: number;
  best: number;
  hints: number;
  card: unknown;
  got: Record<string, unknown>;
  wal: Record<string, unknown>;
  cfg: Record<string, unknown>;
}

function sanitizeSave(raw: SavePayload) {
  return {
    t: clampNum(raw.t, 0, MAX_TS, 0),
    slot: clampInt(raw.slot, 0, 2, 0),
    best: clampInt(raw.best, 1, 99999, 1),
    hints: clampInt(raw.hints, 0, 9999, 0),
    card: sanitizeCard(raw.card),
    got: sanitizeStars(raw.got),
    wal: sanitizeWal(raw.wal),
    cfg: sanitizeCfg(raw.cfg),
  };
}

const SAVE_KEYS = new Set([
  'userId', 't', 'slot', 'best', 'hints', 'card', 'got', 'wal', 'cfg', 'createdAt', 'updatedAt',
]);

interface SaveDocMeta {
  needsMigration: boolean;
  createdAt: unknown;
  diag: {
    hasUid: boolean;
    uidMatch: boolean;
    createdAtType: string;
    extraKeys: string[];
  };
}

const saveMeta = new Map<string, SaveDocMeta>();

function isFirestoreTimestamp(v: unknown): boolean {
  return (
    v !== null &&
    typeof v === 'object' &&
    'toMillis' in v &&
    typeof (v as { toMillis?: unknown }).toMillis === 'function'
  );
}

const cloudApi = {
  get currentUser() {
    return auth.currentUser;
  },
  onAuth(callback: (user: User | null) => void) {
    return onAuthStateChanged(auth, callback);
  },
  async signIn() {
    const cred = await signInWithPopup(auth, googleProvider);
    return cred.user;
  },
  async signOut() {
    await signOut(auth);
  },
  async readSave(uid: string) {
    const path = `saves/${uid}`;
    try {
      const snap = await getDoc(doc(db, 'saves', uid));
      if (!snap.exists() && snap.metadata && snap.metadata.fromCache) {
        throw new Error('offline-cache');
      }
      if (snap.exists()) {
        const raw = snap.data() as Record<string, unknown>;
        const hasUid = 'userId' in raw;
        const hasValidUid = raw.userId === uid;
        const hasValidCreatedAt = isFirestoreTimestamp(raw.createdAt);
        const extraKeys = Object.keys(raw).filter((k) => !SAVE_KEYS.has(k));
        saveMeta.set(uid, {
          needsMigration: !hasValidUid || !hasValidCreatedAt || extraKeys.length > 0,
          createdAt: hasValidCreatedAt ? raw.createdAt : null,
          diag: {
            hasUid,
            uidMatch: hasValidUid,
            createdAtType: hasValidCreatedAt
              ? 'timestamp'
              : raw.createdAt === null
                ? 'null'
                : typeof raw.createdAt,
            extraKeys: extraKeys.slice(0, 10),
          },
        });
      } else {
        saveMeta.delete(uid);
      }
      return {
        exists: snap.exists(),
        data: snap.exists() ? (snap.data() as SavePayload) : null,
      };
    } catch (error) {
      handleFirestoreError(error, OperationType.GET, path);
    }
  },
  async writeSave(uid: string, payload: SavePayload, exists: boolean) {
    const path = `saves/${uid}`;
    const clean = sanitizeSave(payload);
    const meta = saveMeta.get(uid);
    const createdAtVal =
      exists && meta?.createdAt ? meta.createdAt : serverTimestamp();
    try {
      const ref = doc(db, 'saves', uid);
      await setDoc(ref, {
        userId: uid,
        ...clean,
        createdAt: createdAtVal,
        updatedAt: serverTimestamp(),
      });
      const realTs = isFirestoreTimestamp(createdAtVal) ? createdAtVal : null;
      saveMeta.set(uid, {
        needsMigration: false,
        createdAt: realTs,
        diag: {
          hasUid: true,
          uidMatch: true,
          createdAtType: realTs ? 'timestamp' : 'serverTimestamp',
          extraKeys: [],
        },
      });
      return clean;
    } catch (error) {
      const eObj = error as { code?: unknown; message?: unknown };
      const base = error instanceof Error ? error.message : String(error);
      const info = JSON.stringify({
        code: typeof eObj?.code === 'string' ? eObj.code : null,
        mode: exists ? 'set-update' : 'set-create',
        meta: meta?.diag || null,
        t: clean.t,
        hints: clean.hints,
        best: clean.best,
        slot: clean.slot,
        wal: clean.wal,
        gotSize: Object.keys(clean.got).length,
      });
      handleFirestoreError(
        new Error(`${base} | ${info}`),
        exists ? OperationType.UPDATE : OperationType.CREATE,
        path,
      );
    }
  },
  async fetchRank(maxRows = 20) {
    const lim = Math.min(30, Math.max(1, Math.floor(maxRows)));
    try {
      const q = query(
        collection(db, 'leaderboard'),
        orderBy('best', 'desc'),
        limit(lim),
      );
      const snap = await getDocs(q);
      return snap.docs.map((d) => {
        const data = d.data();
        return {
          userId: String(data.userId || d.id),
          nick: String(data.nick || 'Jogador'),
          best: clampInt(data.best, 1, 99999, 1),
          stars: clampInt(data.stars, 0, 99999, 0),
          streak: clampInt(data.streak, 0, 10000, 0),
        };
      });
    } catch (error) {
      handleFirestoreError(error, OperationType.LIST, 'leaderboard');
    }
  },
  async publishRank(
    uid: string,
    entry: { nick: string; best: number; stars: number; streak: number },
  ) {
    const cleanNick = String(entry.nick || '')
      .trim()
      .replace(/[^a-zA-Z0-9À-ÿ _\-]/g, '')
      .slice(0, 18);
    if (cleanNick.length < 2) throw new Error('invalid-nick');
    const clean = {
      nick: cleanNick,
      best: clampInt(entry.best, 1, 99999, 1),
      stars: clampInt(entry.stars, 0, 99999, 0),
      streak: clampInt(entry.streak, 0, 10000, 0),
    };
    const path = `leaderboard/${uid}`;
    try {
      const ref = doc(db, 'leaderboard', uid);
      await setDoc(ref, {
        userId: uid,
        ...clean,
        updatedAt: serverTimestamp(),
      });
      return { userId: uid, ...clean };
    } catch (error) {
      handleFirestoreError(error, OperationType.WRITE, path);
    }
  },
  async removeRank(uid: string) {
    const path = `leaderboard/${uid}`;
    try {
      await deleteDoc(doc(db, 'leaderboard', uid));
    } catch (error) {
      handleFirestoreError(error, OperationType.DELETE, path);
    }
  },
  async fetchRushRank(maxRows = 20) {
    const lim = Math.min(30, Math.max(1, Math.floor(maxRows)));
    try {
      const q = query(
        collection(db, 'rush_leaderboard'),
        orderBy('score', 'desc'),
        limit(lim),
      );
      const snap = await getDocs(q);
      return snap.docs.map((d) => {
        const data = d.data();
        return {
          userId: String(data.userId || d.id),
          nick: String(data.nick || 'Jogador'),
          score: clampInt(data.score, 0, 9999999, 0),
          stages: clampInt(data.stages, 0, 9999, 0),
          bestCombo: clampInt(data.bestCombo, 0, 999, 0),
        };
      });
    } catch (error) {
      handleFirestoreError(error, OperationType.LIST, 'rush_leaderboard');
    }
  },
  async publishRushRank(
    uid: string,
    entry: { nick: string; score: number; stages: number; bestCombo: number },
  ) {
    const cleanNick = String(entry.nick || '')
      .trim()
      .replace(/[^a-zA-Z0-9À-ÿ _\-]/g, '')
      .slice(0, 18);
    if (cleanNick.length < 2) throw new Error('invalid-nick');
    const clean = {
      nick: cleanNick,
      score: clampInt(entry.score, 0, 9999999, 0),
      stages: clampInt(entry.stages, 0, 9999, 0),
      bestCombo: clampInt(entry.bestCombo, 0, 999, 0),
    };
    const path = `rush_leaderboard/${uid}`;
    try {
      const ref = doc(db, 'rush_leaderboard', uid);
      await setDoc(ref, {
        userId: uid,
        ...clean,
        updatedAt: serverTimestamp(),
      });
      return { userId: uid, ...clean };
    } catch (error) {
      handleFirestoreError(error, OperationType.WRITE, path);
    }
  },
  async removeRushRank(uid: string) {
    const path = `rush_leaderboard/${uid}`;
    try {
      await deleteDoc(doc(db, 'rush_leaderboard', uid));
    } catch (error) {
      handleFirestoreError(error, OperationType.DELETE, path);
    }
  },
};

declare global {
  interface Window {
    lpCloud?: typeof cloudApi;
  }
}

window.lpCloud = cloudApi;
window.dispatchEvent(new Event('lp-cloud-ready'));
