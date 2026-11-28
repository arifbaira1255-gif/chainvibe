# ChainVibe

A co-creation and remix social app. You post a short creative **Spark** — a
15-second clip, a voice note, a visual prompt — and other people **Chain** onto
it: remix it, duet it, answer it. Every Spark grows a branching tree of
collaborative content, and the tree is the point.

Flutter front end, self-hosted Node + PostgreSQL back end. No hosted
backend-as-a-service.

---

## What is in here

```
lib/                        Flutter app
  core/
    config/                 build-time configuration (API base URL)
    data/cv_repository.dart the only place that talks to the network
    models/                 domain models + JSON parsing
    providers/              Riverpod providers
    router/                 GoRouter, with deep links
    session/                JWT persistence
    theme/                  colours, typography, theme
  features/
    auth/                   welcome + sign in / sign up
    feed/                   the Pulse feed
    chain_studio/           Create Studio + Spark detail + chain tree
    explore/                trending chains
    activity/               notifications
    profile/                creator profile
  shared/widgets/           glass nav, shimmer, avatars, buttons

server/                     the API
  sql/                      schema, applied in filename order
  src/                      Express app, auth, db, migrations
  test/api.test.js          end-to-end suite against a real database

tools/serve_web.py          static server with SPA fallback
docker-compose.yml          the whole stack, one command
.github/workflows/build.yml CI: tests, web build, APK, release
```

---

## Run it

### The whole stack

```bash
cp .env.example .env
# set JWT_SECRET — the API refuses to start in production without it
openssl rand -base64 48

docker compose up -d --build
```

- Web app: <http://localhost:3000>
- API: <http://localhost:8080/api/health>

The database schema is applied automatically on every boot. The migrations are
idempotent, so restarting is safe.

### Just the API, against a database you already have

```bash
cd server
npm install
export DATABASE_URL=postgres://user:pass@host:5432/chainvibe
export JWT_SECRET=$(openssl rand -base64 48)
node src/migrate.js
node src/index.js
```

### The app

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

`10.0.2.2` is how the Android emulator reaches your machine's localhost. On a
physical device use your machine's LAN address, e.g. `http://192.168.1.20:8080`.

**If you omit `API_BASE_URL`, the app runs in demo mode** — a fully interactive
experience backed by seeded in-memory data. Nothing persists and any
credentials are accepted. It exists so the app is demonstrable before a server
is reachable, and it is labelled as such on screen.

---

## The database

Six tables, all with indexes, constraints and row-level security.

| Table | Purpose |
|---|---|
| `users` | credentials only — email + bcrypt hash. Never returned by any route. |
| `profiles` | the public face of a user. Created automatically on signup. |
| `sparks` | the content. `parent_spark_id` makes the chain; `root_spark_id` finds the thread. |
| `likes` | composite PK, so a double-tap cannot double-count. |
| `follows` | composite PK, self-follow blocked by a check constraint. |
| `notifications` | written only by triggers, never by the client. |
| `reports` | trust and safety. One report per user per Spark. |

### Three decisions worth knowing

**`root_spark_id` is denormalised.** Walking the parent chain to find the
original would be a recursive query on every feed render. A trigger resolves it
once at insert, which turns "give me this whole thread" into one indexed lookup.

**Counters are maintained by triggers, not by the API.** `like_count` and
`chain_count` move inside the same transaction as the row that caused them. A
client-side increment is a lost-update bug waiting to happen under concurrent
likes.

**RLS is defence in depth, not the primary boundary.** The API is the only
thing that talks to the database, and it authorises in `src/auth.js`. RLS is
enabled anyway, with the app role deliberately *not* the table owner, so a
leaked connection still cannot read another user's notifications or write a
Spark as somebody else.

---

## Tests

```bash
# API — needs a running server and a real database
cd server
DATABASE_URL=... API_URL=http://127.0.0.1:8090 node test/api.test.js

# App
flutter analyze
flutter test
```

The API suite is 78 assertions and nothing is mocked: every check reads the
result back out of PostgreSQL. That is deliberate — it is the only way to catch
the bugs that actually occurred while building this, all three of which were
invisible to a mocked test:

1. **RLS blocked signup.** `users` had a deny-all policy and no insert policy,
   so every signup failed with `42501`. Fixed in `002_users_policies.sql`.
2. **The display name was silently dropped.** The signup handler updated
   `profiles` without setting `app.current_user_id`, so the RLS policy matched
   zero rows and the update succeeded while changing nothing.
3. **Trending counted each root as its own chain.** A root stores its own id in
   `root_spark_id`, so the aggregate was one higher than reality on every
   thread.

---

## Android

The release APK is signed with a keystore committed at
`android-keystore/release.p12`. That is a deliberate trade-off: it means the
build works with no manual setup, and it means anyone with read access to this
repository can sign an APK Android will accept as an update. Fine for a
personal project; **not** fine for the Play Store. Before publishing there,
generate your own keystore and add it as `ANDROID_KEYSTORE_BASE64` — the
workflow prefers that secret when it is set.

A stable signing key is what makes an update install over the previous version.
A debug key is regenerated per machine, so every build carries a different
certificate and Android refuses the install — which is the "app not installed"
error.

---

## Deploying the web build

The build is a single-page app, so the server must fall back to `index.html`
for unknown paths or a shared deep link (`/spark/abc`) will 404. `nginx.conf`
does this for the Docker image; `tools/serve_web.py` does it locally.

```bash
flutter build web --release --dart-define=API_BASE_URL=https://api.example.com
python3 tools/serve_web.py build/web 8095
```

---

## Licence

MIT.
