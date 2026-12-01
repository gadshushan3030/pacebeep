# PaceBeep

**Your AI coach writes the workout. Your iPhone beeps it on the lock screen.**

Free, ad-free, open-source iOS interval & gym timer: your personal assistant (Muse, or any MCP client) plans sessions over OAuth; the SwiftUI app runs them as a Live Activity (lock screen / Dynamic Island) with beeps and Done/Skip; with an [Apple Watch](#apple-watch), heart rate and distance come back too; you rate difficulty and the coach sees it.

[![Download on the App Store](https://tools.applemediaservices.com/api/badges/download-on-the-app-store/black/en-us?size=250x83)](https://apps.apple.com/app/pacebeep/id6818211974)

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/gadshushan3030/pacebeep?style=social)](https://github.com/gadshushan3030/pacebeep/stargazers)

**[Get it on the App Store](https://apps.apple.com/app/pacebeep/id6818211974)** · **[pacebeep.vercel.app](https://pacebeep.vercel.app)** · [Connect your AI coach](#connect-your-ai-coach-via-mcp) · [Contributing](#contributing)

No ads, no subscription, no tracking. MIT. Author: [Gad Shushan](https://x.com/ShushanGad) ([@ShushanGad](https://x.com/ShushanGad)).

<!-- PLACEHOLDER: lock-screen Live Activity GIF/screenshot
     Add docs/media/lock-screen-live-activity.gif (see docs/media/README.md), then replace this comment with:
     ![Live Activity on the lock screen: work (orange) and rest (blue)](docs/media/lock-screen-live-activity.gif)
-->

![The iPhone app: today's workout from the coach, a work interval, a rest interval, and the summary with the RPE that goes back to the coach](docs/screenshots/app.png)

## How it works

1. **Coach** — You ask your personal assistant (Muse, or any MCP client) to plan your week.
2. **MCP** — The assistant connects to PaceBeep’s hosted MCP server over OAuth and writes workouts into *your* account.
3. **Phone** — The iPhone app pulls those workouts, plays them with beeps that survive the lock screen, shows a Live Activity, and sends the run + your RPE back to the coach.

![Architecture: runners and AI coaches, two doors into one Next.js app over Postgres](docs/architecture.svg)

Every new account starts with three starter workouts, so you can try the beeps before an assistant is connected.

Your assistant can't add an MCP server (many of the ones you text in WhatsApp can't)? Send it a [coach link](#no-connector-send-it-a-coach-link): one URL it opens, with no sign-in on its side.

## Connect your AI coach via MCP

Production MCP endpoint (OAuth, Streamable HTTP):

```text
https://pacebeep.vercel.app/mcp
```

That URL is the app’s MCP resource (`BETTER_AUTH_URL` + `/mcp`). Discovery and auth metadata are live:

- Protected resource: `https://pacebeep.vercel.app/.well-known/oauth-protected-resource/mcp`
- Authorization server: `https://pacebeep.vercel.app/api/auth` (RFC 8414 via `/.well-known/oauth-authorization-server/api/auth`)

Self-hosted: use `https://<your-app>/mcp` instead (see [Deploy your own](#deploy-your-own-vercel--neon)).

Nothing here is specific to one vendor: any personal assistant that can add a remote MCP server with OAuth can be the coach. What it needs, whoever makes it:

- The URL `https://pacebeep.vercel.app/mcp`, transport **Streamable HTTP**.
- **OAuth 2.1**. The assistant finds the authorization server from the `401` answer (`WWW-Authenticate: Bearer resource_metadata=…`), registers itself (dynamic client registration) and uses PKCE (S256). There is no API key, client id or secret to paste.
- You, once: the assistant gives you a sign-in link; sign in to PaceBeep with the same Apple or Google account as in the app and **Allow** on PaceBeep’s consent page. An assistant can't do this step for you.

### An assistant with a settings screen

Where it lists connectors, integrations, tools or MCP servers: add a custom (remote) MCP server with the URL above and choose OAuth. Hosted assistants reach the URL from their own cloud, so it must be publicly reachable (the hosted endpoint is).

### An assistant you only talk to

In WhatsApp, iMessage or Telegram, ask it in your own words, for example: *“Connect to the MCP server at https://pacebeep.vercel.app/mcp (Streamable HTTP, OAuth) and send me the sign-in link.”* Open the link yourself. If it answers that it can't add an outside MCP server, that is the assistant's own limit and no setting in PaceBeep changes it: send it a [coach link](#no-connector-send-it-a-coach-link) instead.

### An assistant or client configured with a file

```json
{
  "mcpServers": {
    "pacebeep": {
      "type": "http",
      "url": "https://pacebeep.vercel.app/mcp"
    }
  }
}
```

Keep `"type": "http"`: some clients read a `url` with no `type` as a local server and skip it.

After you allow access, try: *“Use PaceBeep: get my summary, then plan three interval sessions this week.”* To cut an assistant off, **Disconnect** it on the web dashboard.

Registry metadata for the same remote server lives in [`server.json`](server.json).

### No connector? Send it a coach link

For an assistant that can open a URL or send an HTTP request, but can't add an MCP server or get through a sign-in page.

1. Make the link. In the iPhone app: **Connect an assistant** on the home screen (App Store version 1.0.4 and later). On the web: [dashboard](https://pacebeep.vercel.app) → Connected → **New coach link**.
2. Paste what it copied into your chat with the assistant: the link, with one line saying what it is for.
3. The assistant opens the link. Its first page holds no training: it only says where the training is (`…/c/<token>?training`), so a chat app that fetches the link to draw a preview receives none of it. The training page shows your recent runs (with RPE and heart rate) and your planned workouts, and tells the assistant how to add workouts with whatever it has:

| The assistant can… | It sends |
|---|---|
| make HTTP requests | `POST https://pacebeep.vercel.app/c/<token>` with a JSON list of workouts as the body |
| drive a browser | the form at the bottom of the page |
| only fetch a page | `GET https://pacebeep.vercel.app/c/<token>?add=<the list, URL-encoded>` |

The answer always starts with what happened (`Added 3 workouts.` or `Not done:` and the reason) and then lists what is planned now, so an assistant that only sees page text can still correct itself. A `GET` answers 200 either way (page-fetching tools tend to hide the body of an error); a `POST` that is not done carries the error status too. Workouts it adds are **pending** until you approve or start them, exactly like a connected coach’s. It can remove a workout a coach added (`POST {"delete":"<id>"}` or `GET …?delete=<id>`), never one you made yourself or one that already has a run.

The link is the key: anyone who has it can read your training and plan workouts, there is no consent screen and no token exchange. Only its SHA-256 is stored, so it is shown once; make another any time. It ends after 30 days without use (reading the training or planning renews it), and **Disconnect** on the dashboard ends it at once. An assistant that was only told “be my coach in PaceBeep” finds all of this at [pacebeep.vercel.app/assistant](https://pacebeep.vercel.app/assistant).

### No MCP? Paste a plan from your assistant

For an assistant that can only write text. Nothing is connected: it writes the plan and you paste it.

1. In the iPhone app: **Paste a plan** on the home screen (App Store version 1.0.4 and later). On the web: [Workouts](https://pacebeep.vercel.app/workouts).
2. **Copy the prompt** and send it to your personal assistant, with what you want: *“a 9-week run-walk plan to my first 5K, 3 days a week.”*
3. Copy its answer and paste it back. The workouts land in your plan, already approved.

The answer is a JSON list of interval workouts (the same fields as `create_workout`); the server validates it, and an error names the workout and field so you can hand it back to the assistant. Pasting the same plan twice adds nothing. Workouts dated before today are left out, and a plan with nothing else is refused. After a paste, **Undo** takes back what it added; when a plan you pasted before is still in your list, **Remove the earlier plan** drops it in one tap. This path is one-way: the assistant doesn’t see your runs or RPE, so it can’t adjust the plan the way a connected coach does.

### MCP tools

| Tool | What it does |
|---|---|
| `get_summary` | Runs and distance for 7/30 days, last run, upcoming workouts |
| `list_workouts` / `get_workout` | Workout plans |
| `create_workout` / `plan_week` | Create one / several scheduled workouts |
| `update_workout` | Change a plan |
| `list_runs` / `get_run` | Runs with planned vs. actual per interval, plus feedback |
| `record_run` | Store a run (`manual` when the runner reports it in chat) |
| `add_run_feedback` | RPE 1–10 and notes for a run |

## Architecture overview

| Path | Role |
|---|---|
| **web/** | Next.js 16 backend + dashboard on Vercel: accounts, workouts, runs, OAuth, MCP at `/mcp` |
| **ios/** | SwiftUI app: timed intervals with background-audio beeps, Live Activity, offline outbox, RPE |
| **ios/PaceBeepWatch/** | watchOS app: a HealthKit workout session started from the phone; heart rate and distance go back with the run |
| **design/** | Canvas source, color and type tokens |
| **docs/** | Architecture brief, launch notes, screenshots, [good first issues](docs/good-first-issues.md) |

```
iPhone (SwiftUI) ──── OAuth 2.1 + PKCE ───┐
                                          ▼
Assistant / MCP client ─────────►  Next.js on Vercel
                                   ├─ /api/auth/*     Better Auth + OAuth 2.1
                                   ├─ /.well-known/*  discovery
                                   ├─ /oauth/consent  you approve each coach
                                   ├─ /api/*          REST for the iPhone app
                                   ├─ /c/<token>      coach link: no connector, no sign-in
                                   └─ /mcp            MCP (token aud = /mcp)
                                            │
                                            ▼
                                   Postgres (Neon), every row scoped by user_id
```

More detail: [docs/AGENT_BRIEF.md](docs/AGENT_BRIEF.md). For MCP builders: [OAuth sequence](docs/oauth-flow.svg), [what Disconnect deletes](docs/disconnect.svg), [idempotent retries](docs/retries.svg). Auth + MCP alone as a template: **[MCP OAuth Starter](https://github.com/gadshushan3030/mcp-oauth-starter)**.

### Screens

With the screen locked, the run stays on the lock screen as a Live Activity, and in the Dynamic Island while you use other apps: orange to run, blue to rest.

![Live Activity on the lock screen while running and while resting](docs/screenshots/live-activity.png)

On the web: the week your coach planned, what you ran and how it felt, and which apps can see your data.

![Web dashboard: the week as seven days with done workouts and their RPE, totals, recent runs, connected apps](docs/screenshots/dashboard.png)

### Accounts, reminders, data

- **Accounts**: Continue with Apple / Google (when configured) or email + password (Better Auth). With Apple or Google on, new accounts come only from them (their emails are verified, so nobody can pre-register a password account on someone else's email); password sign-in keeps working for existing accounts. Set `SIGNUP_ENABLED=false` to close registration entirely. New accounts get three starter workouts.
- **Agents**: dynamic client registration → you approve on `/oauth/consent` → access token bound to `<BETTER_AUTH_URL>/mcp`. **Disconnect** on the dashboard deletes that user’s consent and tokens immediately.
- **Coach links**: for an assistant with no connector. The token in `/c/<token>` is the whole credential (stored hashed); it reads runs and plans, and its workouts arrive `pending`. The pasted address itself shows no training, the link ends after 30 days without use, and **Disconnect** deletes it.
- **Reminders**: coach creates/changes a workout → `pending` → optional APNs push → you approve in the app → local notification at the scheduled time.
- **Data**: `workouts` (plans), `runs` (what happened), `run_feedback` (RPE/notes). Writes carry a `request_id` so retries never duplicate.

![Data model: workouts (the plan), runs (what happened), run_feedback (how it felt)](docs/data-model.svg)

### The iPhone app’s API

The app is another OAuth client of the same server (redirect `app.vercel.pacebeep:/oauth/callback`, PKCE, no secret):

| Route | What it does |
|---|---|
| `GET /api/workouts` | Upcoming / unscheduled workouts (`?blocks=1` for full gym workouts) |
| `POST /api/runs` | `{ request_id, run, feedback? }` — device run + optional RPE; idempotent |
| `POST /api/workouts/approve` | Runner OK for a coach-planned workout |
| `GET /api/workouts/import` | `{ prompt }` — the text to give an assistant so it answers with a plan |
| `POST /api/workouts/import` | `{ text }` — the assistant’s answer as copied; stores its workouts (approved), idempotent. Answers `{ workouts, past, created, earlier }`: ids it added (Undo) and ids left from an earlier pasted plan |
| `POST /api/coach-links` | `{ url, invite }` — a new coach link and the sentence to send it with |
| `POST /api/devices` | APNs token registration (`DELETE` on sign-out) |

## Run locally (web)

Requires Node 22+ and Docker.

```bash
cd web
npm install
npm run db:up
cp .env.example .env.local   # then fill BETTER_AUTH_SECRET (openssl rand -hex 32)
npm run db:migrate
npm run dev -- -p 3200
```

Open http://localhost:3200 and create an account. Local MCP URL: `http://localhost:3200/mcp`.

## Run on your iPhone (ios)

Requires Xcode 26 and an Apple ID (a free one works; the app then expires after 7 days).

1. Xcode → Settings → Accounts → add your Apple ID.
2. The project’s team and bundle id are in `ios/Config.xcconfig`. Building your own copy: `cp ios/Local.xcconfig.example ios/Local.xcconfig` and set your team id and a bundle id of your own there.
3. Connect the iPhone, turn on Settings → Privacy & Security → Developer Mode, open `ios/PaceBeep.xcodeproj` and Run.
4. First launch: trust the developer in Settings → General → VPN & Device Management.

Every build defaults to `https://pacebeep.vercel.app` (`SERVER_URL` in `ios/Config.xcconfig`), not only the App Store build — so a local Run without an override writes to the live server. To use your own backend, set `SERVER_URL` in `Local.xcconfig`: `http:/$()/localhost:3200` in the simulator, or your Mac’s LAN address on a physical device. On a device that LAN address must also be `BETTER_AUTH_URL` in `web/.env.local`: the app requests tokens with `resource = <SERVER_URL>/mcp` (`ios/PaceBeep/Auth.swift`), and the server checks JWT `aud` against `MCP_RESOURCE` (`${BETTER_AUTH_URL}/mcp` in `web/lib/auth.ts` / `web/lib/bearer.ts`). If those disagree, sign-in fails.

Sign in once, ask your assistant to plan your week, and workouts show up under **From your coach**; pull to refresh. Workouts are cached and finished runs wait in an outbox, so a gym without signal is fine.

The whole workout is rendered into one audio track (silence with beeps at exact times) and played with the background audio mode, so iOS keeps the app alive with the screen locked. After a run the app shows whether the audio played without gaps. Full (gym) workouts wait for **Done** / **Ready** / **Skip** — including on the Live Activity — so the phone can stay locked.

### Apple Watch

<img src="docs/screenshots/watch/1-run.png" width="180" alt="The Watch during a run: an orange RUN 4/6 banner, the time left, heart rate and what comes next"> <img src="docs/screenshots/watch/2-rest.png" width="180" alt="The Watch during a rest: a blue REST 4/6 banner, the time left, heart rate and the next run">

With a paired Apple Watch that has PaceBeep (it comes with the iPhone app), **Start** on the iPhone opens the Watch app on a HealthKit workout session (`HKHealthStore.startWatchApp(toHandle:)`): a run, strength training, or mixed cardio for a workout with both, indoors for a treadmill run. The phone stays the beeper and keeps the intervals, and the Watch shows the one you're in: a phase banner (orange to run, blue to rest), the time left as the biggest thing on the screen, your heart rate and what comes next, with a tap on the wrist as each part begins and one click 3 seconds before a timed part ends. **Done** and **Ready** are on the screen. A swipe to the right has **Pause**, **Skip** and **End workout** (which stops the run on the phone); a swipe to the left, the target pace, distance, workout time and the next parts.

- The session is mirrored to the iPhone (`startMirroringToCompanionDevice`), so the two keep talking with the phone locked. The phone sends the Live Activity's state over it (`WatchPhase`) at each part, on pause and resume, and every 10 s; the Watch ticks the clock from its dates.
- At the end the Watch sends its heart-rate readings with their times. The phone works out the average and maximum for the run and for each interval from its own segment times, and uploads them with the distance. The coach sees them in its run reads (`avg_hr`, `max_hr`): an "easy" run at 165 bpm was not easy.
- HealthKit saves the workout itself, so it shows once in Fitness, with calories, and moves the Activity rings. A run under 5 minutes (a quick test) is dropped.
- Only the averages, maximums and distance leave the device. Individual readings, calories and routes stay in Health. The app reads heart rate, distance and active/resting energy, and writes workouts.

## Deploy your own (Vercel + Neon)

1. Import the repo in Vercel with **Root Directory = `web`**.
2. **Storage → Create Database → Neon (Free)**, connect it with env prefix `DATABASE` (gives `DATABASE_URL`).
3. Environment variables: `BETTER_AUTH_SECRET` (`openssl rand -hex 32`), `BETTER_AUTH_URL` (your production URL), optionally `SIGNUP_ENABLED`.
4. Optional Google / Apple sign-in and APNs: see `web/.env.example` and the comments there for redirect URIs and key setup. Google: while the OAuth consent screen is in "Testing", only listed test users can sign in; to open it, fill the Branding page (home page, `/privacy`, `/terms`) and click **Publish app**.
5. Deploy. The build (`vercel-build`) applies `web/db/migrations/*.sql` before `next build`. Only `main` deploys (`web/vercel.json` turns off deployments for other branches): the environment variables are production-only, and giving previews the production `DATABASE_URL` would let any branch migrate the production database.

## Security notes

- No secrets in the repo: `.env*` is ignored; only `.env.example` is committed.
- Assistants never get a key – only a short-lived access token (1 hour) and a refresh token, after you approve. **Disconnect** revokes both.
- Every query and write is scoped to the signed-in user; cross-user access returns “not found”.
- Users can delete their account (Account page); data and assistant connections go with it.
- Public pages: `/privacy` and `/terms` (review them for your own deployment – they name the operator and contact).

**Disconnect** is per user: it deletes that user’s consent, refresh tokens and access tokens, never the shared client registration. See [docs/disconnect.svg](docs/disconnect.svg).

**Retries** are safe: a lost response followed by a retry with the same `request_id` returns the same run. See [docs/retries.svg](docs/retries.svg).

## Roadmap

- iOS: GPS distance and pace for outdoor runs.
- Password reset for password accounts (needs an email provider).
- See also open [issues](https://github.com/gadshushan3030/pacebeep/issues) and [good first issues](docs/good-first-issues.md).

## Contributing

Issues and pull requests are welcome — from a typo to a new MCP tool.

- **[CONTRIBUTING.md](CONTRIBUTING.md)** — setup, PR checklist, how to pick a starter task
- **[CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)** — Contributor Covenant
- **[docs/good-first-issues.md](docs/good-first-issues.md)** — 10 small, real tasks ready to open as `good first issue`

If PaceBeep is useful to you, a star helps other runners and MCP builders find it. App Store reviews help too.

## License

MIT – see [LICENSE](LICENSE).
