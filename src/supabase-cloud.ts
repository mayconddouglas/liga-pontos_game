import { createClient, type Session, type SupabaseClient, type User } from '@supabase/supabase-js';

// Cliente Supabase do Liga Pontos (substitui o Firebase).
// Mantém exatamente a mesma interface window.lpCloud que o index.html já usa:
// currentUser {uid,email}, onAuth, signIn/signOut (Google),
// readSave/writeSave, fetchRank/publishRank/removeRank,
// fetchRushRank/publishRushRank/removeRushRank.
//
// Configuração (variáveis públicas do Vite, definidas na Vercel):
//   VITE_SUPABASE_URL=https://<project-ref>.supabase.co
//   VITE_SUPABASE_PUBLISHABLE_KEY=sb_publishable_...  (ou VITE_SUPABASE_ANON_KEY)
// A chave publicável pode ficar no front-end: quem protege os dados é o RLS
// (ver supabase/schema.sql). Nunca coloque a secret/service_role key aqui.

const SUPABASE_URL = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const SUPABASE_KEY = (import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY ||
  import.meta.env.VITE_SUPABASE_ANON_KEY) as string | undefined;

const supabase: SupabaseClient | null =
  SUPABASE_URL && SUPABASE_KEY ? createClient(SUPABASE_URL, SUPABASE_KEY, { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true } }) : null;

export interface CloudUser {
  uid: string;
  email: string | null;
  avatar: string | null;
}

let session: Session | null = null;

function toCloudUser(user: User | null | undefined): CloudUser | null {
  return user ? { uid: user.id, email: user.email ?? null, avatar: (user.user_metadata?.avatar_url as string) ?? null } : null;
}

function requireClient(): SupabaseClient {
  if (!supabase) throw new Error('supabase-not-configured');
  return supabase;
}

function cleanNick(raw: string): string {
  const nick = String(raw || '')
    .trim()
    .replace(/[^a-zA-Z0-9À-ÿ _\-]/g, '')
    .slice(0, 18);
  if (nick.length < 2) throw new Error('invalid-nick');
  return nick;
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

const cloudApi = {
  get currentUser(): CloudUser | null {
    return toCloudUser(session?.user);
  },
  onAuth(callback: (user: CloudUser | null) => void) {
    if (!supabase) {
      callback(null);
      return () => {};
    }
    let alive = true;
    supabase.auth.getSession().then(({ data }) => {
      if (!alive) return;
      session = data.session;
      callback(toCloudUser(session?.user));
    });
    const { data: sub } = supabase.auth.onAuthStateChange((_event, next) => {
      session = next;
      callback(toCloudUser(next?.user));
    });
    return () => {
      alive = false;
      sub.subscription.unsubscribe();
    };
  },
  async signIn() {
    const client = requireClient();
    const { error } = await client.auth.signInWithOAuth({
      provider: 'google',
      options: {
        redirectTo: window.location.origin + window.location.pathname,
        queryParams: { prompt: 'select_account' },
      },
    });
    if (error) throw error;
    // O navegador redireciona para o Google e volta com a sessão na URL;
    // o onAuth acima avisa o jogo quando a sessão chega.
    return null;
  },
  async signOut() {
    const client = requireClient();
    const { error } = await client.auth.signOut();
    if (error) throw error;
    session = null;
  },
  async readSave(uid: string) {
    const client = requireClient();
    const { data, error } = await client
      .from('game_saves')
      .select('t,slot,best,hints,card,got,wal,cfg')
      .eq('user_id', uid)
      .maybeSingle();
    if (error) throw error;
    return { exists: Boolean(data), data: data as SavePayload | null };
  },
  async writeSave(uid: string, payload: SavePayload, _exists: boolean) {
    const client = requireClient();
    const clean = sanitizeSave(payload);
    const { error } = await client.from('game_saves').upsert(
      {
        user_id: uid,
        ...clean,
        updated_at: new Date().toISOString(),
      },
      { onConflict: 'user_id' },
    );
    if (error) throw error;
    return clean;
  },
  async fetchRank() {
    const { data, error } = await requireClient().rpc('campaign_friends_rank');
    if (error) throw error;
    return (data || []).map((row: any) => ({
      userId: String(row.user_id),
      nick: '@' + String(row.nick || 'jogador'),
      best: clampInt(row.fase, 1, 99999, 1),
      stars: clampInt(row.estrelas, 0, 99999, 0),
      streak: clampInt(row.sequencia, 0, 10000, 0),
      online: !!row.online,
    }));
  },
  async publishRank(
    uid: string,
    entry: { nick: string; best: number; stars: number; streak: number },
  ) {
    const client = requireClient();
    const clean = {
      nick: cleanNick(entry.nick),
      best: clampInt(entry.best, 1, 99999, 1),
      stars: clampInt(entry.stars, 0, 99999, 0),
      streak: clampInt(entry.streak, 0, 10000, 0),
    };
    const { error } = await client.from('leaderboard').upsert(
      { user_id: uid, ...clean, updated_at: new Date().toISOString() },
      { onConflict: 'user_id' },
    );
    if (error) throw error;
    return { userId: uid, ...clean };
  },
  async removeRank(uid: string) {
    const client = requireClient();
    const { error } = await client.from('leaderboard').delete().eq('user_id', uid);
    if (error) throw error;
  },
  // Temporada mensal da Corrida: rush_rank_all devolve só o placar do
  // mês atual (America/Sao_Paulo); histScore é o recorde histórico, que
  // continua valendo título e troca de nick mesmo com o mês zerado.
  async fetchRushRank() {
    const { data, error } = await requireClient().rpc('rush_rank_all');
    if (error) throw error;
    return (data || []).map((row: any) => ({
      userId: String(row.user_id),
      nick: '@' + String(row.nick || 'jogador'),
      score: clampInt(row.score, 0, 9999999, 0),
      stages: clampInt(row.stages, 0, 9999, 0),
      bestCombo: clampInt(row.best_combo, 0, 999, 0),
      season: typeof row.season === 'string' ? row.season : null,
      histScore: clampInt(row.hist_score, 0, 9999999, 0),
    }));
  },
  async fetchRushLastSeason() {
    const { data, error } = await requireClient().rpc('rush_last_season');
    if (error) throw error;
    return data || null;
  },
  // entry = resultado de UMA corrida. Com season=true (padrão) entra no
  // placar do mês e no recorde histórico. Republicar o recorde antigo
  // usa season=false, para o placar do mês não herdar pontuação velha.
  async publishRushRank(
    uid: string,
    entry: { nick: string; score: number; stages: number; bestCombo: number },
    opts?: { season?: boolean },
  ) {
    const client = requireClient();
    const clean = {
      nick: cleanNick(entry.nick),
      score: clampInt(entry.score, 0, 9999999, 0),
      stages: clampInt(entry.stages, 0, 9999, 0),
      bestCombo: clampInt(entry.bestCombo, 0, 999, 0),
    };
    const { data, error } = await client.rpc('rush_publish', {
      p_nick: clean.nick,
      p_score: clean.score,
      p_stages: clean.stages,
      p_best_combo: clean.bestCombo,
      p_season: opts?.season !== false,
    });
    if (error) throw error;
    return { userId: uid, ...clean, season: data?.season ?? null, seasonScore: data?.season_score ?? null, histScore: data?.hist_score ?? null };
  },
  async removeRushRank(_uid: string) {
    const { error } = await requireClient().rpc('rush_remove');
    if (error) throw error;
  },
  // Duelo online (salas por código; resultado lacrado no servidor)
  async duelCreate(name: string, base: number) {
    const { data, error } = await requireClient().rpc('duel_create', {
      p_name: name,
      p_base: base,
    });
    if (error) throw error;
    return data;
  },
  async duelJoin(code: string, name: string) {
    const { data, error } = await requireClient().rpc('duel_join', {
      p_code: code,
      p_name: name,
    });
    if (error) throw error;
    return data;
  },
  async duelState(code: string, token: string) {
    const { data, error } = await requireClient().rpc('duel_state', {
      p_code: code,
      p_token: token,
    });
    if (error) throw error;
    return data;
  },
  async duelSubmit(
    code: string,
    token: string,
    time: number,
    moves: number,
    undos: number,
    ideal: number,
  ) {
    const { data, error } = await requireClient().rpc('duel_submit', {
      p_code: code,
      p_token: token,
      p_time: Math.round(time),
      p_moves: moves,
      p_undos: undos,
      p_ideal: ideal,
    });
    if (error) throw error;
    return data;
  },
  // Social: perfil @nick, amizades e presente de moedas (login opcional)
  async profileMe() {
    const { data, error } = await requireClient().rpc('profile_me');
    if (error) throw error;
    return data;
  },
  async profileSet(nick: string) {
    const { data, error } = await requireClient().rpc('profile_set', { p_nick: nick });
    if (error) throw error;
    return data;
  },
  async profileAvatar(url: string | null) {
    const { data, error } = await requireClient().rpc('profile_avatar', { p_url: url });
    if (error) throw error;
    return data;
  },
  async friendSearch(nick: string) {
    const { data, error } = await requireClient().rpc('friend_search', { p_nick: nick });
    if (error) throw error;
    return data;
  },
  async friendRequest(nick: string) {
    const { data, error } = await requireClient().rpc('friend_request', { p_nick: nick });
    if (error) throw error;
    return data;
  },
  async friendRespond(nick: string, accept: boolean) {
    const { data, error } = await requireClient().rpc('friend_respond', {
      p_nick: nick,
      p_accept: accept,
    });
    if (error) throw error;
    return data;
  },
  async friendList() {
    const { data, error } = await requireClient().rpc('friend_list');
    if (error) throw error;
    return data;
  },
  async friendRequests() {
    const { data, error } = await requireClient().rpc('friend_requests');
    if (error) throw error;
    return data;
  },
  async coinSend(nick: string, amount: number) {
    const { data, error } = await requireClient().rpc('coin_send', {
      p_nick: nick,
      p_amount: amount,
    });
    if (error) throw error;
    return data;
  },
  async notifications() {
    const { data, error } = await requireClient().rpc('notifications');
    if (error) throw error;
    return data;
  },
  async notificationsSeen() {
    const { data, error } = await requireClient().rpc('notifications_seen');
    if (error) throw error;
    return data;
  },
  track: async (event: string) => { try { await requireClient().rpc('track_event', { p_event: event }); } catch {} },
  async presencePing() {
    const { data, error } = await requireClient().rpc('presence_ping');
    if (error) throw error;
    return data;
  },
  async coinClaim() {
    const { data, error } = await requireClient().rpc('coin_claim');
    if (error) throw error;
    return data;
  },
  async duelChallenge(nick: string, base: number) {
    const { data, error } = await requireClient().rpc('duel_challenge', {
      p_nick: nick,
      p_base: base,
    });
    if (error) throw error;
    return data;
  },
  async duelAccept(code: string) {
    const { data, error } = await requireClient().rpc('duel_accept', { p_code: code });
    if (error) throw error;
    return data;
  },
  async duelProgress(code: string, token: string, prog: unknown) {
    const { data, error } = await requireClient().rpc('duel_progress', {
      p_code: code,
      p_token: token,
      p_prog: prog,
    });
    if (error) throw error;
    return data;
  },
  async duelDecline(code: string) {
    const { data, error } = await requireClient().rpc('duel_decline', { p_code: code });
    if (error) throw error;
    return data;
  },
  async myAcceptedChallenges() {
    const { data, error } = await requireClient().rpc('my_accepted_challenges');
    if (error) throw error;
    return data || [];
  },
  async duelRematchDecline(code: string, token: string) {
    const { data, error } = await requireClient().rpc('duel_rematch_decline', { p_code: code, p_token: token });
    if (error) throw error;
    return data;
  },
  async duelRematch(code: string, token: string) {
    const { data, error } = await requireClient().rpc('duel_rematch', {
      p_code: code,
      p_token: token,
    });
    if (error) throw error;
    return data;
  },
};

declare global {
  interface Window {
    lpCloud?: typeof cloudApi;
  }
}

window.lpCloud = cloudApi;
window.dispatchEvent(new Event('lp-cloud-ready'));
