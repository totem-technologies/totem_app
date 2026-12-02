# Sessions architecture contract

## Admission authority and rollout status

The Flutter admission implementation is **server-only**: Django owns policy, requests,
queue, decisions, durable membership and activation records. LiveKit enforces
connection permissions as reconciled by the server. The client presents
server-derived state and sends authenticated commands; local presence, tokens,
metadata, packets or client storage are not admission authority. There must be no
hidden client enforcement toggle, fallback to cooperative admission, or second
client-owned admission implementation. A missing admission response, disabled
endpoint, stale state or unavailable server must not silently admit a user.

The server rollout checklist is **NOT READY**. The current Django implementation
still defaults `SERVER_ENFORCED_ADMISSION` off, and admission endpoints return
`404 feature_disabled` while it is off. Removing that gate and verifying mandatory
server enforcement are cutover prerequisites; the flag is not a client setting,
a fail-open fallback, or a documented toggle rollback. Compatible participant and
Keeper clients, an effective upgrade gate and the other blockers must be addressed
before cutover. Follow `totem/rooms/ADMISSION_ROLLOUT.md` for deployment and
rollback, including draining old rooms and accounting for previously issued tokens.

## Ownership

| Concern | Authority and ownership |
|---|---|
| Admission policy, queue and decisions | Django; the current `Room.keeper` uses authenticated API commands. The admission panel is a presentation of server snapshots, not an owner of decisions. |
| Admission and participation | Django tracks durable admission, attempts, connection confirmation and activation. Approval, connectivity and successful activation are distinct states. |
| Room state and turn order | The backend owns versioned room state and turn order; `SessionStateReducer` maintains a client projection. Presence alone does not authorize participation. |
| Waiting connection | Pre-join owns the connected LiveKit room and preview tracks while `ServerParticipantAdmission` observes the connection and synchronizes with Django. The observer does not own the room. |
| Active connection | After authorization, pre-join transfers the **same room** and preview tracks through a single-claim handoff to `SessionRuntime`. The runtime owns active transport and observer lifetimes and disposes the observer before the room. Approval must not cause a second token request, connection or deliberate disconnect. |
| Capture and publication | Pre-join owns preview capture until transfer; the room media owner and `LocalMedia`/`RoomMedia` adapters own accepted tracks and publication. Preserve Safari track reuse and video rendering safeguards. |
| Session features and presentation | Feature services own chat, reactions, turns and moderation; panels and effects observe state and issue intents. Mounting or dismissing a panel must not create or destroy admission or transport ownership. |

One resource has one owner; derived state is read-only. Session entry and attempt
generations fence stale asynchronous callbacks. Joining is single-flight, cleanup
is serialized and idempotent, and normal leave awaits resource release. Provider
scope and screen lifetime alone do not prove a LiveKit resource has been released.

## Admission flow and recovery

The existing room join API establishes the connection and returns the initial
admission view. The observer starts from that view and refreshes the participant's
server snapshot as needed, including after connection, permission, or notification
events. A participant is approved only when the server view is admitted, the room
connection is connected, and local media permissions are present; an admitted
snapshot without those local conditions remains pending. Admission observes the
room and tracks but does not own them or reconnect on its own. A waiting
participant can cancel the current request. Refresh and synchronization failures
are surfaced and retried with bounded backoff; waiting requests can expire based
on server-provided expiry. Server snapshots, not presence or notifications, are
authoritative, and the client does not run a permanent short-interval polling loop.

On reconnection or permission changes, refresh the server view and synchronize
admitted state with the server. Notifications, including `totem.admission.v2`,
and permission changes are refresh hints, not decisions. Fetch updated snapshots
after relevant events and commands, and do not infer approval from presence or an
event.

The Keeper's **Require approval to join** setting is Django's per-Session
`approval_required` policy, changed through the settings API by the current
Keeper, not a local enforcement toggle. Turning it off processes eligible
pending requests and auto-approves eligible newcomers; bans, permanent
exclusions and explicit reapproval requirements still apply. Turning it on
does not revoke prior approvals. The server's current Keeper authorization and
version checks apply even when clients reconnect or the Keeper changes.

See [the admission README](../../packages/totem_core/lib/features/sessions/admission/README.md)
for endpoint and command details, and `totem/rooms/ADMISSION_API.md` in the
server repository for the complete contract.

## Security boundary and validation

Fail closed in the client when authoritative admission or required permissions
cannot be verified; do not activate, publish, or grant access based on a local
fallback. This is not a claim that all private data is protected. Waiting
connections can receive LiveKit broadcasts even when they cannot subscribe to
media. Client-side targeting of chat or reactions is only a best-effort
mitigation: stale, old or modified clients can broadcast. Old/full-permission
tokens and existing connections are not instantly revoked by a flag change;
LiveKit outages, token replay and identity-addressed permission races also limit
revocation. Verify behavior on the deployed LiveKit configuration rather than
assuming immediate invalidation or confidentiality.

Admission snapshots are server-owned state; LiveKit presence and local media
permissions are observed separately. Recipient projections, where available, are
advisory and fail closed when presence is unavailable, not confidentiality
controls.

Before cutover, validate the full Keeper and participant workflows,
reconnection and replacement SIDs, partial failures, outage recovery, capacity,
security controls and rollback using real LiveKit users, including Safari. The
server rollout checklist requires at least four users; mocked transport tests do
not establish real-device behavior or a confidentiality guarantee.
