# Session admission

Admission is coordinated by the local server API. The server owns the request state and approval policy; clients display its snapshots and submit actions. The client does not maintain a fallback local roster or decide admission independently.

## Participant flow

1. Join the session through the existing room join API. Its response includes the initial admission view and is used to establish the room connection.
2. `ServerParticipantAdmission` observes that externally owned connection and starts from the admission view in the join response. It refreshes the participant's view from the server and reacts to connection, permission, and notification events by refreshing again.
3. A participant is considered approved only when the server view is admitted, the connection is connected, and local media permissions are present. An admitted view without those local conditions stays pending; admission itself does not reconnect or own the room or tracks.
4. A waiting participant can cancel the current request. On reconnect or permission changes, the client refreshes and synchronizes admitted state with the server.

Refresh/synchronization failures are retained as errors and retried with bounded exponential backoff (up to 60 seconds). Waiting requests can expire according to the server-provided expiry. Closed, declined, cancelled, expired, and blocked states are interpreted from the server response.

## Keeper flow

`SessionAdmissionService` is owned by the session coordinator, not the UI. It fetches the Keeper snapshot only while the connected local identity matches the current Keeper. It exposes waiting requests, permanently declined requests, approval policy, and admitted identities to the UI.

Keeper actions are sent to the API and followed by a snapshot refresh:

- approve or decline selected waiting request IDs;
- approve all IDs in the current waiting snapshot;
- allow a permanently declined request;
- cancel a waiting request;
- update whether approval is required;
- synchronize admission, optionally for one identity.

The service serializes actions and refreshes, clears its snapshot when room/Keeper authority changes or the session disconnects, and refreshes on connection, metadata, and admission notification events. UI-visible snapshots are unavailable to non-Keepers or when authority is no longer current.

## API boundary

`ParticipantAdmissionRepository` wraps the room join and “my admission” API calls. `KeeperAdmissionRepository` wraps the Keeper snapshot, decision, settings, cancellation, and synchronization API calls. Both use the generated client API and shared API error handling. The API client is configured by the application; paths, authentication, payload schemas, server policy, and authorization are defined by that local server API rather than by a client-side admission protocol.

The admission notification is a refresh hint, not authoritative state. Server snapshots remain the source of truth. The client-side media-permission check is local readiness, not a guarantee that server permissions are correctly configured or that a transport-level confidentiality boundary exists.

## Ownership

The room connection is created and owned by the surrounding session/pre-join flow. `ServerAdmissionConnection` is an observation interface; `ServerParticipantAdmission` subscribes to its events and disposes the observer during teardown. The admission observer must not take ownership of the room or its tracks.
