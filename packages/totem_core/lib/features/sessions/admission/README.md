# Session admission

Keeper admission is server-authoritative. The Keeper reads the current snapshot with `GET /admission`, updates approval policy with `PATCH /admission/settings`, and applies approve, decline, permanent-decline, or allow decisions with `POST /admission/decision`. Each successful mutation refreshes the snapshot so the UI reflects committed state.

The backend also exposes `GET /admission/me` for the current participant, `DELETE /admission/entries/{request_id}` to cancel a waiting request, and `POST /admission/sync` to reconcile the current participant's LiveKit permissions and attendance.

The admission panel presents the server's waiting entries. A client-side admission message or cached roster is not an authorization boundary; the backend enforces admission and LiveKit permissions.
