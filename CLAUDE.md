# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Flutter mobile client (iOS/Android) rebuilding the existing web **Idea Board**
app as a native app with full feature parity. This is a **client rebuild,
not a redesign** — see [`Idea-Board-Mobile-PRD.md`](Idea-Board-Mobile-PRD.md)
for the full plan and phased delivery scope.

It talks to the **same backend, database, and auth provider** as the web app,
which lives in a sibling, independent git repo at `../Feedback_Board`:

- Backend: the Express API in `Feedback_Board/server` — **unchanged**.
- Database: Neon Postgres, schema at `Feedback_Board/server/db/schema.sql` — **unchanged**.
- Auth: Clerk, same project as web, via `clerk_flutter` instead of Clerk's web hooks.
- Contract: `Feedback_Board/packages/shared/types.ts` and
  `Feedback_Board/packages/shared/api-contract.md` are the frozen source of
  truth for every request/response shape this app sends and parses. Do not
  invent an endpoint or field that isn't documented there — if a feature
  needs something the API doesn't provide, that's a backend change request
  (see PRD §9 for the anticipated gaps), not something to work around
  client-side.

All business logic (idea lifecycle transitions, team-scoped visibility,
role permissions, rate limits) is enforced server-side. This app is UI +
wiring only — it should never re-implement a rule that the API already
enforces, only reflect the result (e.g. show/hide UI based on the role
returned by `GET /api/me`, not a locally-computed guess).

**Decision (2026-07-13, PRD §7): mobile is permanently member-scoped, with
no role branching anywhere** — every signed-in account sees the exact same
4-tab shell regardless of `role`, not even a single tab hidden/shown by
role. Analytics, the moderation queue, and all admin CRUD
(Users/Teams/Categories/Audit Log/bulk moderation/export/retention/pending
approvals) are **web-only and out of scope for mobile**, permanently — not
deferred to a later phase. The Analytics tab that existed in the Phase 0/1
shell skeleton was removed for this reason; don't reintroduce role-gated
navigation without a deliberate product decision to reverse §7.

## Current status

PRD Phase 0, Phase 1, and Phase 2 are fully implemented; Phase 3 is now
fully implemented client-side, including push notifications, though push
won't actually deliver on-device until a real Firebase project's config
files are provisioned (see PRD §11 for the phase breakdown):

- **Phase 0** — Clerk auth wiring, `GET /api/me` + approval gate, app shell.
- **Phase 1 (MVP)** — Board (list/search/filter), idea submit/detail, status
  changes, voting, comments, My Ideas, profile/avatar, dark mode.
- **Phase 2** — Duplicate detection on submit, anonymous submissions, 🚩
  report-idea action, in-app notifications.
- **Phase 3** — Collaborators (members), documents, resource links, and now
  push notifications (Step 3.8) are all implemented. The backend side (the
  `device_tokens` table, `POST`/`DELETE /api/me/device-tokens`, the FCM
  `push.ts` service — see
  [`Backend-Change-Request-Device-Tokens.md`](Backend-Change-Request-Device-Tokens.md),
  now marked implemented) lives in `Feedback_Board`, a separate repo, and is
  still uncommitted there as of 2026-07-14. Client-side:
  `lib/core/device_tokens_repository.dart` wraps the two endpoints,
  `lib/core/push_notifications_service.dart` requests permission, registers/
  refreshes the FCM token after Clerk sign-in (wired from
  `auth_gate.dart`'s `_ApprovedShell`), unregisters on sign-out
  (`profile_screen.dart`), and deep-links a tapped push into
  `IdeaDetailScreen` via the `ideaId` data field the server attaches
  (`rootNavigatorKey` in `lib/core/navigation.dart` makes this possible
  from a killed-app cold start, where there's no `BuildContext` yet).
  **Still required before push actually works on a device**: a real
  Firebase project's `android/app/google-services.json` (the Gradle plugin
  in `android/app/build.gradle.kts` only applies once that file exists —
  until then the app builds and runs normally with push silently disabled)
  and, for iOS, `GoogleService-Info.plist` added to the `Runner` target in
  Xcode (Copy Bundle Resources) plus the Push Notifications and Background
  Modes → Remote notifications capabilities — none of that can be scripted
  from this Windows checkout since iOS builds need Xcode on macOS.
  `firebase_core`/`firebase_messaging` are pinned to `4.11.0`/`16.4.1` in
  `pubspec.yaml`, not the latest `4.12.0`/`16.4.2` — that newer pairing was
  published 2026-07-13 and fails to compile (`firebase_messaging` 16.4.2
  references a `FirebasePlugin` symbol that doesn't exist in
  `firebase_core` 4.12.0); revisit once a patched release fixes it.

Every screen under `lib/features/` is a real, repository-wired
implementation — none are placeholders anymore. Each screen's top-of-file
doc comment names its PRD phase/step (e.g. `board_screen.dart`: "PRD §8.1
Step 1.1", `documents_section.dart`: "PRD Phase 3, Step 3.2") — check that
comment before touching a screen to confirm which phase's scope it's
actually in.

There is no single-idea `GET` endpoint in the contract — `IdeaDetailScreen`
goes through `IdeasRepository.fetchIdeaById`, which reuses the same
`GET /api/ideas` list the Board tab calls and looks the id up in the
(already visibility-filtered) result. This collapses "idea doesn't exist"
and "a team-scoped idea outside the viewer's team" into the same not-found
state — no special-casing needed, but don't go looking for a
single-idea-fetch endpoint that isn't there.

`test/` has 5 widget/screen tests, all faking the relevant repository so
they're deterministic without a live backend or a second Clerk account:
`widget_test.dart` (smoke test — `PendingApprovalScreen` renders; booting
the real `ClerkAuthBuilder` isn't safe in a widget test without mocking
Clerk's network layer, so nothing exercises `auth_gate.dart` itself yet),
`new_idea_screen_test.dart`, `idea_detail_screen_test.dart`,
`profile_screen_test.dart` (covers the REST-backed avatar/notification-pref
actions only — name-edit and sign-out go through `ClerkAuth` directly and
aren't exercised for the same reason as `widget_test.dart`), and
`report_idea_dialog_test.dart`.

`lib/features/auth/auth_gate.dart` and `lib/features/profile/profile_screen.dart`
use `clerk_flutter`/`clerk_auth` 0.0.16-beta widget/method names — **verified**
against the actual installed package source (not just docs):
`ClerkAuthBuilder.signedInBuilder`/`signedOutBuilder` matches its real
signature, `authState.sessionToken()` returns a `SessionToken` with a `.jwt`
field exactly as consumed in `auth_gate.dart`, and `ClerkAuth.of(context)
.signOut()` matches `ClerkAuthState.signOut()`. `flutter analyze` is clean
apart from 4 pre-existing `deprecated_member_use` infos on
`RadioListTile.groupValue`/`onChanged` in `new_idea_screen.dart` (Flutter
wants a `RadioGroup` ancestor instead, as of Flutter 3.32) — unrelated to
Clerk, not introduced by any change described in this file, and not worth
a migration on their own.

## Commands

Flutter SDK is installed but not on the default shell `PATH` — prepend
`$env:USERPROFILE\dev\flutter\bin` (PowerShell) to use `flutter` in a new
shell. Standard commands apply: `flutter analyze`, `flutter test`,
`flutter test test/some_test.dart` for a single test, `flutter run`,
`flutter build apk` / `flutter build ios`.

## Architecture

- `lib/core/api_client.dart` — the **only** place that calls the network.
  Mirrors the role `web/src/lib/apiClient.ts` plays in the web app, so
  parity with `api-contract.md` stays easy to audit endpoint-by-endpoint.
  Attaches the Clerk session JWT as `Authorization: Bearer <token>` on every
  request via a Dio interceptor set up once in `setTokenProvider`.
- `lib/core/me_repository.dart` — wraps `GET /api/me`. `currentUserProvider`
  (Riverpod `FutureProvider<AppUser>`) is the single source of truth for the
  signed-in user everywhere in the app, including deriving the approval-gate
  state — invalidate it to force a re-fetch (e.g. after sign-up, or polling
  for admin approval) rather than caching `AppUser` separately.
- `lib/models/user.dart` — hand-mirrors the frozen `User` type from
  `Feedback_Board/packages/shared/types.ts`. There is no shared codegen
  between the Dart and TypeScript sides — when the web type changes, this
  file must be updated by hand to match.
- `lib/features/auth/auth_gate.dart` — implements the PRD §6 flow: no Clerk
  session → Clerk sign-in/up UI; session + `approvalStatus` pending/rejected
  → `PendingApprovalScreen`; session + approved → `AppShell`. This is the
  app's root routing decision, made once per auth-state change.
  `AuthGate.build`'s `signedInBuilder` is where the Clerk session token gets
  wired into `ApiClient` — this must happen before any authenticated request
  is made, since `requireAuth` on the server rejects anything without a
  valid bearer token.
- `lib/features/shell/app_shell.dart` — bottom-nav shell (PRD §7), 4 tabs:
  Board, My Ideas, Notifications (with an unread-count badge from
  `notificationsControllerProvider`), Profile. No role branching at all per
  the 2026-07-13 §7 decision above — every signed-in account, regardless of
  `role`, gets the identical shell. Admin-only areas stay web-only, full
  stop, not staged behind a future "More / Admin" entry.
- `lib/features/board/` — `board_screen.dart` (`GET /api/ideas` list,
  search/status/category filters, `GET /api/categories`) and
  `new_idea_screen.dart`, which as of 2026-07-14 is field-for-field parity
  with web's `AddIdeaModal.tsx`: Title, Description, and Document are all
  required client-side (the API contract itself only requires `title` — the
  rest is a mirrored UX rule, not a server one), and a "My team only"
  visibility option is disabled until the caller has a team, with a team
  picker shown when they belong to more than one (`teamId` on
  `IdeasRepository.createIdea`). `POST /api/ideas/check-duplicates` still
  runs before `POST /api/ideas`; a duplicate hit swaps the form for an
  "upvote existing instead" view; `isAnonymous` toggle sends the flag only —
  masking is entirely server-side, see `maskAnonymousIdea` in the backend
  repo. Once the idea exists, the picked document and any staged
  collaborators (via the shared `core/widgets/member_picker.dart`, also used
  by `idea_detail`'s Members section) are attached through
  `documentsRepositoryProvider`/`membersRepositoryProvider` — a failure
  there is non-fatal (the idea is already posted) and surfaces as a warning
  SnackBar on `BoardScreen` instead of blocking navigation.
- `lib/features/idea_detail/idea_detail_screen.dart` — field-for-field
  parity with web's `IdeaDetailModal`. Status changes are deliberately
  **web-only on mobile** as of 2026-07-15 — an earlier version of this
  screen had its own status-change control (web instead puts that on
  `IdeaCard`), but it was removed by product decision; `IdeasRepository` has
  no `setIdeaStatus`/status-wrapper method as a result, matching how
  `flags_repository.dart` deliberately omits the moderation-queue endpoints.
  Composes `widgets/members_section.dart` (collaborators, Phase 3 Step 3.1),
  `widgets/documents_section.dart` (Phase 3 Step 3.2), and
  `widgets/resource_links_section.dart` (Phase 3 Step 3.3). The private
  Messages thread (Step 1.7) is likewise **removed as of 2026-07-15** — this
  screen now always shows the public Comments section, with no tab switch;
  `widgets/message_thread.dart`, `core/messages_repository.dart`, and
  `models/idea_message.dart` were deleted along with it (the server's
  `GET`/`POST /api/ideas/:id/messages` endpoints are unaffected — nothing
  client-side calls them anymore, matching `PATCH /api/ideas/:id/status`'s
  status above).
- `lib/features/my_ideas/my_ideas_screen.dart` — `GET
  /api/ideas?submitterId=<self>&sort=oldest` (PRD §11 Step 1.8).
- `lib/features/notifications/notifications_screen.dart` —
  `NotificationsRepository` (`GET`/`PATCH /api/notifications`, `POST
  /api/notifications/read-all`) (PRD §11 Step 2.7).
- `lib/features/profile/profile_screen.dart` — avatar/notification-preference
  via `MeRepository`; name-edit and sign-out go through `ClerkAuth` directly
  (no REST endpoint for name) (Phase 1, Step 1.9/1.10).
- `lib/core/{comments,documents,flags,ideas,members,messages,notifications,
  resources,device_tokens}_repository.dart` — one repository per feature
  area, same "only place that calls this slice of the network" pattern as
  `api_client.dart`/`me_repository.dart`. `flags_repository.dart` in
  particular only ever calls `POST /api/flags` (create) — the
  moderation-queue `GET`/`PATCH /api/flags/...` side is
  `team_lead`/`company_admin`-only and stays web-only per §7/§8.6, so
  there's deliberately no list/resolve method on it.
- `lib/core/push_notifications_service.dart` / `lib/core/navigation.dart` —
  PRD §11 Step 3.8. `PushNotificationsService.registerForCurrentUser` is
  called from `_ApprovedShell` in `auth_gate.dart` (idempotent — safe to
  call on every rebuild), wraps FCM permission/token setup, and calls
  `device_tokens_repository.dart`; `unregisterCurrentToken` is called from
  `profile_screen.dart`'s sign-out. `navigation.dart`'s `rootNavigatorKey`
  (wired to `MaterialApp.navigatorKey` in `app.dart`) is what lets a tapped
  push deep-link into `IdeaDetailScreen` from a killed-app cold start, where
  no `BuildContext` exists yet. Every entry point is wrapped so a missing
  native Firebase config (no `google-services.json`/`GoogleService-Info.plist`
  yet in this checkout) degrades to "push silently disabled," not a crash.
- `lib/core/widgets/report_idea_dialog.dart` — the shared 🚩 report-idea
  dialog, used by both `IdeaCard` and `IdeaDetailScreen`.
- `lib/core/theme.dart` / `theme_provider.dart` — dark mode. `theme.dart`
  builds Material 3 light/dark `ThemeData` mirroring web's CSS color
  tokens; `theme_provider.dart` is a purely client-side `ThemeMode`
  preference (no API call) persisted via `shared_preferences`, not tied to
  browser `localStorage` (PRD §8.9 / Step 1.10).

State management is **Riverpod** (`flutter_riverpod`) — the PRD left this as
an open implementation choice (Riverpod vs Bloc), but Phases 0–2 and most of
Phase 3 are now built on it throughout `lib/`, so treat it as settled rather
than still swappable.

## Working across the two repos

`Feedback_Board` (sibling directory, separate git repo) is the backend and
the web app. When implementing a mobile feature:

1. Read the endpoint's contract in `Feedback_Board/packages/shared/api-contract.md`
   first — auth requirement, exact request/response shape, error strings.
2. Cross-check `Feedback_Board/CLAUDE.md` for how that feature actually
   behaves server-side (permission checks, edge cases, known issues) — it
   has detailed per-feature notes accumulated across the web app's build.
3. If a needed capability isn't in the contract, that's a backend change
   request to raise with the team, not something to fake or infer
   client-side (PRD §9 lists the anticipated gaps: push-token registration,
   upload-encoding compatibility check, CORS/mobile-origin smoke test, and
   a possible `submitterEmail` field on `Idea`). Push-token registration is
   the one currently in flight — see
   [`Backend-Change-Request-Device-Tokens.md`](Backend-Change-Request-Device-Tokens.md)
   for the concrete spec awaiting sign-off; use that doc as the template
   for writing up any new gap you find.
