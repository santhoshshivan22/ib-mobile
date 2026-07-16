# Idea Board — Mobile App PRD (Flutter)

## 1. Purpose

The company-wide **Idea Board** already exists as a web application (React
+ Express + Postgres/Neon + Clerk). This PRD defines the plan to deliver the
**same product** as a native mobile app built in **Flutter**, reusing:

- The **same backend** (Express API, unchanged unless a genuine gap is found)
- The **same database** (Neon Postgres, unchanged schema)
- The **same auth provider** (Clerk — via its Flutter SDK instead of the
  custom web hooks)

This is a **client rebuild, not a product redesign**. The mobile app should
feel native to iOS/Android, but every workflow, permission rule, and piece of
business logic must match the web app exactly, since both clients talk to
one shared source of truth.

## 2. Goals

- Ship a Flutter app (iOS + Android) with full feature parity with the web
  app, delivered in phases that mirror how the web app itself was phased.
- Zero duplication of business logic on the client: all rules (lifecycle
  transitions, visibility, permissions, rate limits) stay server-side and
  are enforced by the existing API — the mobile app is a new UI on the same
  contract.
- No backend/database changes required for parity features. Any endpoint
  gap discovered during build is called out explicitly as a backend change
  request, not silently worked around in the client.
- Consistent identity: a user signed into both web and mobile is the same
  Clerk user, same role, same team, same data.

## 3. Non-Goals

- No new business features beyond what the web app already has (that's a
  separate roadmap decision).
- No offline-first data model. Basic caching/optimistic UI is in scope;
  full offline editing/sync is not.
- Not rebuilding or changing `packages/shared/api-contract.md`,
  `types.ts`, or `schema.sql` — these stay frozen contracts, same as they
  are for the web team.
- Chat-channel integration remains out of scope (it was already deferred
  on web — see `CLAUDE.md`).

## 4. Users & Roles (unchanged from web)

| Role | Mobile experience |
|---|---|
| `member` | Submit/browse ideas, vote, comment, message, manage own profile |
| `team_lead` | All member actions + team-scoped analytics, merge/re-tag ideas, manage flags for their team |
| `company_admin` | All of the above company-wide + user/team/category management, audit log, exports, retention settings, identity reveal, signup approvals |

Role and team assignment are decided server-side (`users` table) — the app
never lets a user grant themselves elevated access; it only shows/hides UI
based on the role returned by `GET /api/me`.

## 5. Architecture

```
┌─────────────────────┐        ┌─────────────────────┐
│   Flutter App        │        │   React Web App      │
│  (iOS / Android)      │        │   (existing)          │
└──────────┬───────────┘        └──────────┬───────────┘
           │  HTTPS + Clerk session JWT               │
           └───────────────┬───────────────┘
                            ▼
                 ┌─────────────────────┐
                 │  Express API          │  (unchanged)
                 │  server/src/routes    │
                 └──────────┬───────────┘
                            ▼
                 ┌─────────────────────┐
                 │  Neon Postgres        │  (unchanged schema)
                 └─────────────────────┘
```

- **Auth**: Clerk's official Flutter SDK (`clerk_flutter` /
  `clerk_auth`) handles sign-in/sign-up and issues a session token, which is
  attached as a Bearer token on every API call — exactly what the Express
  middleware (`requireAuth`) already expects from the web client.
- **API client**: one Dio/http-based `ApiClient` class in Flutter, mirroring
  the role `web/src/lib/apiClient.ts` plays on web — the *only* place that
  calls the network. This keeps parity easy to audit endpoint-by-endpoint
  against `api-contract.md`.
- **State management**: Riverpod or Bloc (pick one, apply consistently) —
  decision left to the mobile dev, not a product requirement.
- **Push notifications**: new for mobile. In-app notifications already exist
  server-side (`notifications` table, `GET/PATCH /api/notifications`); for
  mobile we add a device-token registration endpoint so the existing
  notification-creation triggers (status change, comment, digest) can also
  fire a push. This is the one place a small backend addition is expected —
  called out in §9.

## 6. Authentication Workflow

Mirrors the web app's Clerk-headless approach, adapted to mobile UI
conventions:

1. **Sign up**: name, email, password (matches web — no separate username
   field; `username` mirrors `name` server-side via `syncUser`).
2. Clerk creates the account and returns a session.
3. App calls `GET /api/me` → `syncUser` runs server-side, creating/updating
   the `users` row. New users default to `approvalStatus: 'pending'` unless
   their email is in `ADMIN_EMAILS`.
4. **Approval gate**: if `approvalStatus !== 'approved'`, the app shows a
   "Pending Approval" screen (mirrors `PendingApproval.tsx`) instead of the
   main app shell, and polls or refreshes `GET /api/me` to detect approval.
5. **Sign in**: email + password (or Clerk-supported social/passkey options
   if enabled) → session token stored securely (`flutter_secure_storage`) →
   attached to all subsequent requests.
6. **Session refresh / sign-out**: handled by Clerk SDK; on sign-out, clear
   local cache and secure storage.

```
[Open App] → [Has valid Clerk session?] 
   ├─ No → [Sign In / Sign Up] → [Clerk authenticates] 
   └─ Yes → [GET /api/me]
                 ├─ approvalStatus = pending  → [Pending Approval screen]
                 ├─ approvalStatus = rejected → [Rejected / contact admin screen]
                 └─ approvalStatus = approved → [Main App Shell]
```

## 7. Information Architecture / Navigation

**Decision (2026-07-13): mobile is member-scoped only, permanently.** Every
signed-in account sees the exact same shell regardless of `role` — there is
no role-based branching anywhere in the mobile UI, not even to show/hide a
single tab. `team_lead`/`company_admin`-only features (Analytics, Moderation
queue, Users/Teams/Categories/Audit Log CRUD, bulk moderation, export,
retention, pending approvals) are **web-only** and explicitly out of scope
for this app — not deferred to a later phase, just not planned here at all.
If that changes, it's a deliberate future decision, not an assumption to
build ahead of.

Bottom navigation (mobile-idiomatic replacement for the web sidebar):

1. **Board** (home) — idea list, search, filters
2. **My Ideas** — ideas the signed-in user submitted, oldest first
3. **Notifications** — bell equivalent, badge count
4. **Profile** — avatar, name, notification preference, theme, sign out

## 8. Feature Workflows (parity checklist)

Each feature below already exists on the API; the mobile task is UI +
wiring, not new logic.

### 8.1 Board & Idea lifecycle
- List ideas (`GET /api/ideas`), respecting team-scoped visibility
  (a `'team'`-visibility idea outside the viewer's team returns 404, so the
  app simply won't show it — no special-casing needed).
- Submit idea (`POST /api/ideas`): title, description, visibility, category,
  optional `isAnonymous`.
- **Duplicate detection**: before submit, call
  `POST /api/ideas/check-duplicates`; if matches are found, show them with
  an "Upvote existing instead" action, same as `AddIdeaModal` on web.
- **Idea detail**: tapping a card opens a detail screen (mirrors
  `IdeaDetailModal`) with full description, metadata, resource links,
  collaborators, documents, and comment thread.
- **Status changes**: `PATCH /api/ideas/:id/status`, respecting the
  `TRANSITIONS` state machine (`submitted → under_review → planned →
  in_progress → done`, or `declined` from any non-terminal state). UI only
  offers legal next states — the server still enforces this either way.
- **Voting**: upvote/un-vote, self-vote and duplicate-vote rejected
  server-side (surface the existing error message, don't re-implement the
  check).

### 8.2 Comments & Private Messages
- Threaded public comments per idea, soft-delete moderation
  (role-gated deletion).
- Private 1:1 message thread per idea between submitter and
  manager-of-record — a separate screen/tab within idea detail, never
  merged visually with public comments (this separation is a permission
  boundary, not just a UI choice).

### 8.3 Collaborators, Documents, Resources
- **Collaborators**: submitter can search the user directory
  (`GET /api/directory`) and add/remove members; everyone who can view the
  idea can see the member list.
- **Documents**: submitter can upload PDF/Word/plain-text/PNG/JPEG (8MB cap,
  base64 upload) and download/delete; same view-for-all,
  manage-for-submitter-or-admin rule.
- **Resource links**: plain URLs, same permission shape as documents.

### 8.4 Anonymous submissions & identity reveal
- `isAnonymous` ideas show a masked submitter everywhere, including to
  admins browsing the board.
- Only `company_admin`, via a dedicated "Reveal identity" action
  (`GET /api/ideas/:id/identity`), can see the real submitter — every reveal
  is logged server-side (`admin_reveal_log`). No client-side caching of a
  revealed identity beyond the current session view.

### 8.5 Notifications
- In-app notification list (`GET/PATCH /api/notifications`), created
  server-side on status changes and new comments.
- Per-user preference (`immediate`/`digest`/`off`) editable from Profile.
- **New for mobile**: register device push token after login so the
  existing triggers can also send a push (see §9).

### 8.6 Flags / Moderation — **web-only, not building for mobile** (see §7)
- 🚩 the report action itself (any user can flag an idea) is in scope, since
  it's a member-facing action — implement this when reached.
- The moderation queue and act-on-flags actions are `team_lead`/
  `company_admin`-only and stay on web per the §7 decision.

### 8.7 Analytics — **web-only, not building for mobile** (see §7)
- Fully `team_lead`/`company_admin`-gated; nothing here applies to mobile's
  member-only scope. The Analytics tab that existed in the Phase 0/1 shell
  skeleton was removed for this reason.

### 8.8 Admin tools — **web-only, not building for mobile** (see §7)
- Users/Teams/Categories CRUD, pending approvals, user restriction toggle,
  bulk moderation, export, retention, audit log — all `team_lead`/
  `company_admin`-only, all stay on web.

### 8.9 Profile
- View/edit name, avatar (base64 upload, 2MB cap, PNG/JPEG/WebP).
- Notification preference.
- Theme toggle (light/dark) — mirrors the web's CSS-variable-driven dark
  mode; on Flutter this maps to `ThemeData`/`ThemeMode`, persisted locally
  (e.g. `shared_preferences`), not tied to browser `localStorage`.
- Sign out.

## 9. Gaps / Backend additions likely needed

These are the only points where mobile may require something beyond a pure
client build — flagged for team sign-off before touching any frozen
contract:

1. **Push notification device registration**: a new small endpoint (e.g.
   `POST /api/me/device-tokens`) to store a token per user/device so the
   existing notification triggers can fan out to push, plus a push-sending
   integration (FCM/APNs) in `services/`. This is additive — it does not
   change any existing endpoint or transition logic.
2. **File handling on mobile**: uploads (avatar, documents) already accept
   base64 JSON — confirm mobile multipart/base64 encoding matches what
   `documents.routes.ts` / `avatar.routes.ts` expect; no server change
   expected here, just a compatibility check.
3. **CORS / mobile origin**: mobile apps don't send a browser `Origin`
   header the same way; confirm the Express CORS config doesn't
   inadvertently depend on that (Bearer-token auth should make this a
   non-issue, but worth a smoke test against the Render-deployed API).
4. **Submitter email on `Idea`** (raised during mobile Step 1.9/1.10 avatar
   work): mobile idea cards want to show the submitter's email next to
   their name/avatar, but `Idea` (`packages/shared/types.ts`) only exposes
   `submitterId`/`submitterName`/`submitterUsername`/`submitterHasAvatar` —
   no email field, and web doesn't show it anywhere near an idea either
   today. Needs, if approved:
   - `submitterEmail: string | null` added to `Idea` in
     `packages/shared/types.ts` (nullable to match how anonymous ideas
     already blank submitter identity).
   - The server repository/query that builds `Idea` rows (same join that
     already resolves `submitterName`/`submitterHasAvatar`) updated to
     also select the submitter's email.
   - `api-contract.md`'s documented `Idea` response shape updated to match.
   - **Privacy note**: unlike name/username, email is currently only ever
     exposed via `GET /api/me` (self) or the admin-only `GET /api/users` —
     surfacing it on every idea to every viewer who can see that idea is a
     materially broader visibility change than the existing fields, and
     should get explicit sign-off on that basis before implementing.
   Until this lands, mobile has no client-side way to show it — the data
   simply isn't in the response.

Anything else discovered during build should be logged as its own change
request against `api-contract.md`, not patched around silently.

## 10. Non-Functional Requirements

- **Performance**: idea list should paginate/lazy-load, not fetch
  everything at once (match whatever paging `GET /api/ideas` already
  supports).
- **Security**: session tokens in secure storage only; never log tokens;
  respect the same 403/404 semantics the API returns (e.g. a `'team'`-scoped
  idea's 404 must render as "not found," not a permission error, to avoid
  leaking existence).
- **Rate limiting**: the existing 20 submissions / 40 votes per 5 minutes
  limiter returns `429` — the app should surface this as a friendly
  "slow down" message, not a generic error.
- **Accessibility**: platform-native accessibility (screen reader labels on
  icon-only buttons, sufficient contrast in both themes), matching the
  intent of the web app's aria-label pass.
- **Cross-platform consistency**: iOS and Android should be functionally
  identical; platform-specific polish (share sheets, haptics, system back
  gesture) is fine, feature availability is not.

## 11. Phased Delivery Plan

Mirrors how the web app itself was phased, so scope stays reviewable in
similar-sized chunks:

| Phase | Scope |
|---|---|
| **Mobile Phase 0** | Clerk Flutter auth wired to existing backend; `GET /api/me` + approval gate; app shell + navigation skeleton |
| **Mobile Phase 1 (MVP)** | Board, idea submit/detail, status changes, voting, comments, My Ideas, profile/avatar, dark mode |
| **Mobile Phase 2** | Duplicate detection, anonymous submissions, 🚩 report action, in-app notifications. Admin reveal, moderation queue, and analytics are **web-only** per §7 — dropped from mobile scope, not deferred. |
| **Mobile Phase 3** | Collaborators, documents, resource links, push notifications. Admin CRUD (users/teams/categories), bulk moderation, export, retention, audit log are **web-only** per §7 — dropped from mobile scope, not deferred. |

Each phase should end in a build that passes the same kind of end-to-end
smoke test the web suite uses conceptually (auth → submit → lifecycle →
visibility/permission checks) — even if the actual test tooling differs
between Flutter and the existing Vitest/Supertest suite.

## 12. Open Questions

- Push notification provider: FCM for both platforms, or FCM + APNs
  natively? (Affects §9 backend work.)
- Minimum supported OS versions for iOS/Android.
- Whether biometric unlock (Face ID/fingerprint) should gate re-opening the
  app, given Clerk sessions persist.
- State management library choice (Riverpod vs. Bloc) — implementation
  detail, but worth a one-time team decision for consistency.

## 13. Success Criteria

- A user can perform every workflow in §8 on mobile with results identical
  to the web app for the same account (same visibility, same permissions,
  same data).
- No changes to `packages/shared/types.ts`, `api-contract.md`, or
  `schema.sql` beyond the additive, sign-off-approved items in §9.
- Both apps (web and mobile) can be used interchangeably by the same user
  without data conflicts, since both hit the same API and database.
