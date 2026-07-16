# Backend change request: push notification device tokens

**Status:** implemented in `Feedback_Board` (uncommitted) — schema, repository,
routes (`POST`/`DELETE /api/me/device-tokens`), contract entry, and the
`push.ts` FCM service (using the modular `firebase-admin/app` +
`firebase-admin/messaging` API, not the pre-v12 namespace API originally
sketched below) are all in place and typecheck clean. Still open: open
questions 2 and 3 below (who provisions the Firebase project/credentials,
and whether mobile calls the `DELETE` on sign-out) — push silently no-ops
until `FCM_PROJECT_ID`/`FCM_CLIENT_EMAIL`/`FCM_PRIVATE_KEY` are set. Mobile
Step 3.8 (Flutter/FCM client work) can now proceed against this contract.
**Raised by:** mobile client work, blocking PRD §11 Mobile Phase 3 / Step 3.8
**Scope:** purely additive — no existing endpoint, table, or transition logic
changes. Confirmed via grep of `server/src` and `server/db/schema.sql`: no
`device_tokens` table and no route currently exists.

## Why

Mobile Step 3.8 (push notifications) needs a way to associate a Firebase/APNs
device token with a signed-in user so the existing notification triggers
(status change, comment — see `createNotificationSafely` call sites in
`comments.routes.ts` / `status.routes.ts`) can also fan out a push, not just
write an in-app `notifications` row. This is exactly the gap the PRD already
anticipated in §9.1 — this doc turns that anticipated gap into a concrete
spec for sign-off.

## Proposed schema addition (`server/db/schema.sql`)

```sql
CREATE TABLE IF NOT EXISTS device_tokens (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token      TEXT NOT NULL,
  platform   TEXT NOT NULL CHECK (platform IN ('ios', 'android')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (token)
);
CREATE INDEX idx_device_tokens_user_id ON device_tokens(user_id);
```

`UNIQUE (token)` so re-registering the same token (e.g. app reinstall on the
same device) upserts rather than accumulating duplicates — registration
should be `INSERT ... ON CONFLICT (token) DO UPDATE SET user_id = $1,
platform = $2`, which also handles the token moving to a different account
on a shared/reset device.

## Proposed endpoints (`server/src/routes/me.routes.ts`)

Follows the existing `meRouter` conventions (`requireAuth` already applied
at router level, `ApiResponse<T>` envelope, same error-shape style as
`PATCH /api/me/notification-preference`).

```
POST /api/me/device-tokens
  body: { token: string, platform: 'ios' | 'android' }
  -> upsert into device_tokens, scoped to req.user!.id
  -> 200 { data: { id, token, platform, createdAt } }
  -> 400 if token missing/empty or platform not in ('ios','android')

DELETE /api/me/device-tokens/:token
  -> delete the row WHERE token = $1 AND user_id = req.user!.id
  -> 200 { data: undefined }
  -> call on sign-out so a stale token doesn't keep receiving another
     account's pushes on a shared device
```

No changes needed to `packages/shared/api-contract.md`'s existing entries —
this is a new section, not a modification of a frozen one. A
`DeviceToken` type gets added to `packages/shared/types.ts` mirroring
`Notification`'s shape.

## Proposed push-sending integration (`server/src/services/push.ts`)

New file, same pattern as `services/email.ts` (lazy singleton client,
exported `send*` functions) — using `firebase-admin` for FCM, which covers
Android natively and iOS via FCM's APNs passthrough, so one integration
covers both platforms without a separate raw APNs client.

```ts
import admin from 'firebase-admin';

let app: admin.app.App | undefined;

function getApp(): admin.app.App {
  if (!app) {
    app = admin.initializeApp({
      credential: admin.credential.cert({
        projectId: process.env.FCM_PROJECT_ID,
        clientEmail: process.env.FCM_CLIENT_EMAIL,
        privateKey: process.env.FCM_PRIVATE_KEY?.replace(/\\n/g, '\n'),
      }),
    });
  }
  return app;
}

export async function sendPushToUser(tokens: string[], title: string, body: string): Promise<void> {
  if (tokens.length === 0) return;
  await getApp().messaging().sendEachForMulticast({
    tokens,
    notification: { title, body },
  });
}
```

Wire this into `createNotificationSafely` (or call alongside it at each of
its current call sites) so every existing trigger point gains push for
free rather than duplicating trigger logic. Needs three new env vars
(`FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL`, `FCM_PRIVATE_KEY`) and a
`firebase-admin` dependency in `server/package.json`.

## What this does NOT touch

- No change to `notifications` table, `GET/PATCH /api/notifications`, or
  any existing notification-creation call site's signature — push is
  additive fan-out from the same trigger, not a replacement.
- No change to `notification_preference` semantics (`immediate` / `digest`
  / `off`) — respect the existing preference before sending a push, same
  as the in-app row already does.
- Doesn't touch anything in PRD §7's web-only admin scope.

## Open questions for whoever signs off

1. Confirm `firebase-admin` (vs. a lighter FCM HTTP v1 client) is
   acceptable as a new server dependency.
2. Confirm who provisions the Firebase project / service-account
   credentials referenced by the three new env vars.
3. Decide whether `DELETE /api/me/device-tokens/:token` is called from
   mobile sign-out immediately, or deferred to a later cleanup pass (stale
   tokens are harmless — FCM returns an error mobile can ignore — but
   explicit cleanup is tidier).
