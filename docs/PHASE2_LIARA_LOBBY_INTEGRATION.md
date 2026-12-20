# Phase 2 — Liara lobby and room integration

## Scope and safety

- Work is isolated on `feature/phase2-liara-lobby-integration`.
- `main` is unchanged.
- Do not reset, truncate, recreate, or destructively migrate the production database.
- Keep the existing Liara PostgreSQL data and player records.
- Production API origin verified by the operator: `https://mafia-radical-api2.liara.run`.

## Confirmed integration defects in the current main branch

1. `lib/features/lobby/providers/lobby_realtime_provider.dart` defaults `MAFIA_USE_MOCK` to `true`, so the realtime lobby can display fabricated players without reaching Liara.
2. Its default WebSocket URL points at the old `api.mafia-radical.ir` host, not the verified `mafia-radical-api2.liara.run` origin.
3. `lib/features/lobby/data/lobby_socket.dart` constructs query parameters `roomId` and `playerId`; the backend upgrade handler requires `roomCode` and a valid JWT `token`.
4. The socket sends `ready` with field `value`; the backend expects field `ready`.
5. The backend snapshot sends player field `username`; the client parser reads `name`.
6. The backend snapshot does not currently include `isHost`; the client state relies on it for host controls.
7. The client sends `kick`, `start`, and `seat` WebSocket messages, while the backend currently implements only `ready` and `chat` and rejects other operations.
8. The client currently ignores incoming `chat` events.
9. `lib/features/lobbies/lobby_hub_screen.dart` creates a `local_` lobby in local Riverpod state and uses local chat/game-start behavior; it is not the authenticated server room flow.
10. `lib/router/app_router.dart` passes a placeholder player ID (`me`) to the realtime lobby route instead of resolving the authenticated session identity.
11. The auth screen stores the JWT and player ID in SharedPreferences, but the realtime lobby provider does not load and pass them to the socket.

## Required implementation sequence

- Unify the API base URL configuration used by auth and the API client.
- Add a session provider that safely reads the stored access token and player ID.
- Replace local-only lobby listing/creation/join flows with authenticated API calls:
  - `GET /api/v1/rooms`
  - `POST /api/v1/rooms`
  - `POST /api/v1/rooms/join`
- Build the WSS URL using the verified API origin, room code, and JWT token; never log the token-bearing URI.
- Disable mock mode in production builds and make mock use explicit for tests only.
- Align WebSocket payloads and player snapshots with the backend contract.
- Implement server-authorized chat, ready state, and supported host actions; do not advertise unsupported actions in the UI.
- Poll or push authoritative room state and handle reconnects without duplicating membership.
- Add tests for API serialization, WebSocket protocol compatibility, and multi-client room lifecycle.
- Run Flutter analysis/tests and backend CI before opening a reviewable PR.

## Acceptance criteria

- Two separately authenticated devices can list the same waiting room.
- One device creates a room; another joins using its room code.
- Both devices see the same server-sourced player list and readiness state.
- Chat sent from one device is received by the other.
- Invalid tokens and non-members are rejected.
- Host-only actions are enforced server-side.
- Starting a room is reflected in authoritative server state for every member.
- Existing player records, wallets, and purchase data remain unchanged.

## Current status

This file records a source-code audit and implementation plan only. No production server or database changes have been made. No functional lobby integration change has been merged.
