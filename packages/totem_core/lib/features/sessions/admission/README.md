# Session admission

Admission is coordinated by the local server API. The server owns the request state and approval policy; clients display its snapshots and submit actions. The client does not maintain a fallback local roster or decide admission independently.

## Participant flow

1. Join the session through the existing room join API. Its response includes the initial admission view and is used to establish the room connection.
2. `ServerParticipantAdmission` observes that externally owned connection and starts from the admission view in the join response. It refreshes the participant's view from the server and reacts to connection, permission, and notification events by refreshing again.
3. A participant is considered approved only when the server view is admitted, the connection is connected, and local media permissions are present. An admitted view without those local conditions stays pending; admission itself does not reconnect or own the room or tracks.
4. A waiting participant can cancel the current request. On reconnect or permission changes, the client refreshes and synchronizes admitted state with the server.

If join returns `WAITING_FULL`, the server may retain a queued request without issuing a token. Pre-join reads the admission view, offers cancellation, and performs bounded refreshes without creating a room. Once admitted, the participant explicitly retries join to obtain a token; admission is still checked against effective permissions after connecting.

Refresh/synchronization failures and pending views are retried with bounded exponential backoff. Resume, reconnection, and permission events can trigger further refreshes. Waiting requests can expire according to the server-provided expiry. Closed, declined, cancelled, expired, and blocked states are interpreted from the server response.

## Keeper flow

`SessionAdmissionService` is owned by the session coordinator, not the UI. It fetches the Keeper snapshot only while the connected local identity matches the current Keeper. It exposes waiting requests, permanently declined requests, approval policy, and admitted identities to the UI.

Keeper actions are sent to the API and followed by a snapshot refresh:

- approve or decline selected waiting request IDs;
- approve all IDs in the current waiting snapshot;
- allow a permanently declined request;
- cancel a waiting request;
- update whether approval is required;
- synchronize admission, optionally for one identity.

The service excludes overlapping commands and coalesces refreshes, clears its snapshot when room/Keeper authority changes or the session disconnects, and refreshes on connection, metadata, and admission notification events. A transient refresh failure leaves the last snapshot visible with an error; UI-visible snapshots are unavailable to non-Keepers or when authority is no longer current.

## API boundary

The session repository exposes join, admission reads, decisions, settings, cancellation, and synchronization through the generated client and shared API error handling. The server defines paths, authentication, payload schemas, policy, and authorization; there is no client-side admission protocol.

The admission notification is a refresh hint, not authoritative state. Server snapshots remain the source of truth. The client-side media-permission check is local readiness, not a guarantee that server permissions are correctly configured or that a transport-level confidentiality boundary exists.

## Ownership

The room connection is created and owned by the surrounding session/pre-join flow. `ServerAdmissionConnection` is an observation interface; `ServerParticipantAdmission` subscribes to its events and disposes the observer during teardown. The admission observer must not take ownership of the room or its tracks.
