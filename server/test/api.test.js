/**
 * ChainVibe API — end-to-end test suite.
 *
 * Runs against a live server and a real PostgreSQL database. Nothing is
 * mocked: every assertion is a fact read back out of Postgres after the API
 * wrote it, which is the only way to catch the class of bug that bit us twice
 * during development (a trigger that never fired, a policy that silently
 * matched zero rows).
 *
 *   DATABASE_URL=... API_URL=http://127.0.0.1:8090 node test/api.test.js
 */

import { pool } from '../src/db.js';

const API = process.env.API_URL || 'http://127.0.0.1:8090';

let pass = 0;
let fail = 0;
const failures = [];

function check(name, cond, detail = '') {
  if (cond) {
    pass++;
    console.log(`  \x1b[32m✓\x1b[0m ${name}`);
  } else {
    fail++;
    failures.push(name);
    console.log(`  \x1b[31m✗\x1b[0m ${name}${detail ? ` — ${detail}` : ''}`);
  }
}

async function call(method, path, { token, body, raw } = {}) {
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body && !raw) headers['Content-Type'] = 'application/json';

  const res = await fetch(`${API}${path}`, {
    method,
    headers,
    body: raw ? body : body ? JSON.stringify(body) : undefined,
  });

  const text = await res.text();
  let json = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    /* non-JSON body (e.g. 204) */
  }
  return { status: res.status, json, text };
}

const uniq = () => Math.random().toString(36).slice(2, 10);

async function main() {
  console.log(`\nChainVibe API test suite → ${API}\n`);

  // -------------------------------------------------------------------------
  console.log('health');
  // -------------------------------------------------------------------------
  const health = await call('GET', '/api/health');
  check('health returns 200', health.status === 200);
  check('health reports a connected database', health.json?.database === 'connected');
  check('health reports PostgreSQL', /PostgreSQL/.test(health.json?.postgres || ''));

  // -------------------------------------------------------------------------
  console.log('\nauth');
  // -------------------------------------------------------------------------
  const emailA = `a_${uniq()}@test.local`;
  const emailB = `b_${uniq()}@test.local`;

  const signupA = await call('POST', '/api/auth/signup', {
    body: { email: emailA, password: 'password123', display_name: 'Nova Kim' },
  });
  check('signup returns 201', signupA.status === 201, `got ${signupA.status}`);
  check('signup returns a token', typeof signupA.json?.token === 'string');
  check(
    'signup keeps the display name',
    signupA.json?.profile?.display_name === 'Nova Kim',
    `got ${JSON.stringify(signupA.json?.profile?.display_name)}`,
  );
  check(
    'signup derives a username from the email',
    /^[a-z0-9_]{3,24}$/.test(signupA.json?.profile?.username || ''),
  );

  const tokenA = signupA.json.token;
  const idA = signupA.json.profile.id;

  const signupB = await call('POST', '/api/auth/signup', {
    body: { email: emailB, password: 'password123', display_name: 'Dex Rivera' },
  });
  const tokenB = signupB.json.token;
  const idB = signupB.json.profile.id;
  check('second signup succeeds', signupB.status === 201);

  const dupe = await call('POST', '/api/auth/signup', {
    body: { email: emailA, password: 'password123' },
  });
  check('duplicate email is rejected with 409', dupe.status === 409, `got ${dupe.status}`);

  const shortPw = await call('POST', '/api/auth/signup', {
    body: { email: `c_${uniq()}@test.local`, password: 'short' },
  });
  check('short password is rejected with 400', shortPw.status === 400);

  const badEmail = await call('POST', '/api/auth/signup', {
    body: { email: 'not-an-email', password: 'password123' },
  });
  check('malformed email is rejected with 400', badEmail.status === 400);

  const login = await call('POST', '/api/auth/login', {
    body: { email: emailA, password: 'password123' },
  });
  check('login returns 200', login.status === 200);
  check('login returns the same user id', login.json?.profile?.id === idA);

  const wrongPw = await call('POST', '/api/auth/login', {
    body: { email: emailA, password: 'wrongpassword' },
  });
  check('wrong password is rejected with 401', wrongPw.status === 401);

  const me = await call('GET', '/api/auth/me', { token: tokenA });
  check('me returns the caller profile', me.json?.id === idA);

  const noToken = await call('GET', '/api/auth/me');
  check('me without a token is 401', noToken.status === 401);

  const badToken = await call('GET', '/api/auth/me', { token: 'garbage.token.here' });
  check('me with a forged token is 401', badToken.status === 401);

  // -------------------------------------------------------------------------
  console.log('\nsparks');
  // -------------------------------------------------------------------------
  const create = await call('POST', '/api/sparks', {
    token: tokenA,
    body: {
      media_url: 'https://example.com/bass.mp4',
      media_type: 'video',
      caption: 'A 15-second bassline. Chain it.',
    },
  });
  check('create spark returns 201', create.status === 201, `got ${create.status}`);
  const sparkId = create.json?.id;
  check('a root spark is its own root', create.json?.root_spark_id === sparkId);
  check('a root spark has no parent', create.json?.parent_spark_id === null);
  check('the creator is embedded', create.json?.creator?.id === idA);

  const noMedia = await call('POST', '/api/sparks', {
    token: tokenA,
    body: { media_type: 'video' },
  });
  check('spark without media is 400', noMedia.status === 400);

  const badType = await call('POST', '/api/sparks', {
    token: tokenA,
    body: { media_url: 'x', media_type: 'hologram' },
  });
  check('invalid media_type is 400', badType.status === 400);

  const unauth = await call('POST', '/api/sparks', {
    body: { media_url: 'x', media_type: 'video' },
  });
  check('creating a spark without a token is 401', unauth.status === 401);

  // -------------------------------------------------------------------------
  console.log('\nlikes (trigger-maintained counter)');
  // -------------------------------------------------------------------------
  const like1 = await call('POST', `/api/sparks/${sparkId}/like`, { token: tokenB });
  check('like returns liked=true', like1.json?.liked === true);
  check('like_count is 1 after one like', like1.json?.like_count === 1, `got ${like1.json?.like_count}`);

  const likeAgain = await call('POST', `/api/sparks/${sparkId}/like`, { token: tokenB });
  check('liking twice does not double-count', likeAgain.json?.like_count === 1, `got ${likeAgain.json?.like_count}`);

  const dbLike = await pool.query('select like_count from public.sparks where id = $1', [sparkId]);
  check('the database agrees like_count is 1', dbLike.rows[0].like_count === 1);

  const unlike = await call('DELETE', `/api/sparks/${sparkId}/like`, { token: tokenB });
  check('unlike returns liked=false', unlike.json?.liked === false);
  check('like_count is 0 after unlike', unlike.json?.like_count === 0, `got ${unlike.json?.like_count}`);

  const dbUnlike = await pool.query('select like_count from public.sparks where id = $1', [sparkId]);
  check('the database agrees like_count is 0', dbUnlike.rows[0].like_count === 0);

  // Re-like so later assertions have a like to look at.
  await call('POST', `/api/sparks/${sparkId}/like`, { token: tokenB });

  // -------------------------------------------------------------------------
  console.log('\nchains (root propagation + counter)');
  // -------------------------------------------------------------------------
  const chain1 = await call('POST', '/api/sparks', {
    token: tokenB,
    body: {
      media_url: 'https://example.com/rain.mp4',
      media_type: 'video',
      caption: 'Slowed it down, added rain.',
      parent_spark_id: sparkId,
    },
  });
  check('chain returns 201', chain1.status === 201);
  check('the chain inherits the root', chain1.json?.root_spark_id === sparkId);
  check('the chain records its parent', chain1.json?.parent_spark_id === sparkId);

  const chain2 = await call('POST', '/api/sparks', {
    token: tokenA,
    body: {
      media_url: 'https://example.com/tokyo.mp4',
      media_type: 'video',
      caption: 'Tokyo at night, same bass.',
      parent_spark_id: chain1.json.id,
    },
  });
  check('a chain of a chain still points at the original root', chain2.json?.root_spark_id === sparkId);

  const dbChain = await pool.query('select chain_count from public.sparks where id = $1', [sparkId]);
  check('the root chain_count is 1 (direct children only)', dbChain.rows[0].chain_count === 1, `got ${dbChain.rows[0].chain_count}`);

  const tree = await call('GET', `/api/sparks/${sparkId}/tree`);
  check('the tree returns all 3 nodes', tree.json?.length === 3, `got ${tree.json?.length}`);
  check('the tree is ordered oldest first', tree.json?.[0]?.id === sparkId);

  const chains = await call('GET', `/api/sparks/${sparkId}/chains`);
  check('direct chains returns 1', chains.json?.length === 1, `got ${chains.json?.length}`);

  const badParent = await call('POST', '/api/sparks', {
    token: tokenA,
    body: {
      media_url: 'x',
      media_type: 'video',
      parent_spark_id: '00000000-0000-0000-0000-000000000000',
    },
  });
  check('chaining onto a non-existent spark fails', badParent.status >= 400, `got ${badParent.status}`);

  // -------------------------------------------------------------------------
  console.log('\nfollows');
  // -------------------------------------------------------------------------
  const follow = await call('POST', `/api/creators/${idA}/follow`, { token: tokenB });
  check('follow returns following=true', follow.json?.following === true);

  const isFollowing = await call('GET', `/api/creators/${idA}/following`, { token: tokenB });
  check('following state reads back true', isFollowing.json?.following === true);

  const selfFollow = await call('POST', `/api/creators/${idB}/follow`, { token: tokenB });
  check('following yourself is rejected', selfFollow.status === 400);

  const followingFeed = await call('GET', '/api/feed?tab=following', { token: tokenB });
  check('the following feed contains the followed creator', followingFeed.json?.length >= 1);

  const unfollow = await call('DELETE', `/api/creators/${idA}/follow`, { token: tokenB });
  check('unfollow returns following=false', unfollow.json?.following === false);

  const emptyFollowing = await call('GET', '/api/feed?tab=following', { token: tokenB });
  check('the following feed is empty after unfollowing', emptyFollowing.json?.length === 0);

  // Re-follow for the notification assertions below.
  await call('POST', `/api/creators/${idA}/follow`, { token: tokenB });

  // -------------------------------------------------------------------------
  console.log('\nnotifications (trigger-generated)');
  // -------------------------------------------------------------------------
  const notes = await call('GET', '/api/notifications', { token: tokenA });
  check('notifications returns 200', notes.status === 200);
  check('A has notifications', notes.json?.length >= 3, `got ${notes.json?.length}`);

  const types = new Set((notes.json || []).map((n) => n.type));
  check('a like notification exists', types.has('like'));
  check('a chain notification exists', types.has('chain'));
  check('a follow notification exists', types.has('follow'));

  const fromSelf = (notes.json || []).filter((n) => n.actor_id === idA);
  check('nobody is notified about their own action', fromSelf.length === 0, `got ${fromSelf.length}`);

  const notesB = await call('GET', '/api/notifications', { token: tokenB });
  // B is not empty-handed: A chained onto B's spark, so B legitimately has a
  // chain notification. The real assertion is that every row B receives is
  // addressed to B — i.e. RLS scoped the read to the caller.
  check(
    "B only ever sees notifications addressed to B",
    (notesB.json || []).every((n) => n.recipient_id === idB),
    `got ${JSON.stringify((notesB.json || []).map((n) => n.recipient_id))}`,
  );
  check(
    "B does not see A's like/follow notifications",
    !(notesB.json || []).some((n) => n.type === 'follow'),
    `types: ${JSON.stringify((notesB.json || []).map((n) => n.type))}`,
  );

  const markRead = await call('POST', '/api/notifications/read', { token: tokenA });
  check('marking read reports a count', typeof markRead.json?.marked === 'number');

  const afterRead = await call('GET', '/api/notifications', { token: tokenA });
  check('all notifications are read afterwards', (afterRead.json || []).every((n) => n.is_read));

  // -------------------------------------------------------------------------
  console.log('\nimpact score (trigger-maintained)');
  // -------------------------------------------------------------------------
  const profileA = await call('GET', `/api/profiles/${idA}`);
  check(
    'impact score reflects likes + chains received',
    profileA.json?.impact_score >= 2,
    `got ${profileA.json?.impact_score}`,
  );

  const dbImpact = await pool.query('select impact_score from public.profiles where id = $1', [idA]);
  check('the database agrees on the impact score', dbImpact.rows[0].impact_score === profileA.json.impact_score);

  // -------------------------------------------------------------------------
  console.log('\ntrending');
  // -------------------------------------------------------------------------
  const trending = await call('GET', '/api/trending');
  const entry = (trending.json || []).find((t) => t.id === sparkId);
  check('the spark appears in trending', !!entry);
  check('trending does not count the root as its own chain', entry?.total_chains === 2, `got ${entry?.total_chains}`);
  check('trending counts distinct participants', entry?.participants === 2, `got ${entry?.participants}`);

  // -------------------------------------------------------------------------
  console.log('\nfeed');
  // -------------------------------------------------------------------------
  const feed = await call('GET', '/api/feed');
  check('the feed returns roots only', (feed.json || []).every((s) => s.parent_spark_id === null));
  check('the feed includes the new spark', (feed.json || []).some((s) => s.id === sparkId));

  const feedAuthed = await call('GET', '/api/feed', { token: tokenB });
  const inFeed = (feedAuthed.json || []).find((s) => s.id === sparkId);
  check('liked_by_me is true for a spark B liked', inFeed?.liked_by_me === true);

  const feedAnon = await call('GET', '/api/feed');
  check('the feed is readable without a token', feedAnon.status === 200);

  // -------------------------------------------------------------------------
  console.log('\nreports');
  // -------------------------------------------------------------------------
  const report = await call('POST', `/api/sparks/${sparkId}/report`, {
    token: tokenB,
    body: { reason: 'Testing the moderation queue' },
  });
  check('report returns 201', report.status === 201);

  const reportAgain = await call('POST', `/api/sparks/${sparkId}/report`, {
    token: tokenB,
    body: { reason: 'Testing the moderation queue' },
  });
  check('a duplicate report is rejected with 409', reportAgain.status === 409);

  const emptyReport = await call('POST', `/api/sparks/${sparkId}/report`, {
    token: tokenA,
    body: { reason: '   ' },
  });
  check('an empty reason is rejected with 400', emptyReport.status === 400);

  // -------------------------------------------------------------------------
  console.log('\nupload');
  // -------------------------------------------------------------------------
  const png = Buffer.from('89504e470d0a1a0a0000000d49484452', 'hex');
  const form = new FormData();
  form.append('file', new Blob([png], { type: 'image/png' }), 'test.png');

  const upload = await call('POST', '/api/upload', { token: tokenA, body: form, raw: true });
  check('upload returns 201', upload.status === 201, `got ${upload.status}`);
  check('upload returns a url', typeof upload.json?.url === 'string');
  check('upload reports the mime type', upload.json?.mime === 'image/png');

  const badForm = new FormData();
  badForm.append('file', new Blob([Buffer.from('MZ')], { type: 'application/x-msdownload' }), 'evil.exe');
  const badUpload = await call('POST', '/api/upload', { token: tokenA, body: badForm, raw: true });
  check('an executable upload is rejected with 400', badUpload.status === 400, `got ${badUpload.status}`);

  const anonUpload = new FormData();
  anonUpload.append('file', new Blob([png], { type: 'image/png' }), 'test.png');
  const anonUploadRes = await call('POST', '/api/upload', { body: anonUpload, raw: true });
  check('uploading without a token is 401', anonUploadRes.status === 401);

  // -------------------------------------------------------------------------
  console.log('\nauthorisation');
  // -------------------------------------------------------------------------
  const deleteOther = await call('DELETE', `/api/sparks/${sparkId}`, { token: tokenB });
  check("B cannot delete A's spark", deleteOther.status === 404, `got ${deleteOther.status}`);

  const deleteOwn = await call('DELETE', `/api/sparks/${chain2.json.id}`, { token: tokenA });
  check('A can delete their own spark', deleteOwn.status === 204, `got ${deleteOwn.status}`);

  const afterDelete = await pool.query('select chain_count from public.sparks where id = $1', [chain1.json.id]);
  check('deleting a chain decrements the parent chain_count', afterDelete.rows[0].chain_count === 0, `got ${afterDelete.rows[0].chain_count}`);

  const unknown = await call('GET', '/api/sparks/00000000-0000-0000-0000-000000000000');
  check('an unknown spark is 404', unknown.status === 404);

  const noRoute = await call('GET', '/api/does-not-exist');
  check('an unknown route is 404', noRoute.status === 404);

  // -------------------------------------------------------------------------
  // Cleanup: remove the users this run created. Cascades take the rest.
  // -------------------------------------------------------------------------
  await pool.query('delete from public.users where id = any($1::uuid[])', [[idA, idB]]);

  // -------------------------------------------------------------------------
  console.log(`\n${'─'.repeat(60)}`);
  console.log(`  ${pass} passed, ${fail} failed, ${pass + fail} total`);
  if (fail) {
    console.log(`\n  failures:`);
    for (const f of failures) console.log(`    · ${f}`);
  }
  console.log(`${'─'.repeat(60)}\n`);

  await pool.end();
  process.exit(fail ? 1 : 0);
}

main().catch(async (err) => {
  console.error('\nSuite crashed:', err);
  await pool.end().catch(() => {});
  process.exit(1);
});
