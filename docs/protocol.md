# FreeVolleyball — Server protocol (version 1)

How a client talks to the dedicated server (`_newhierarchy/server/`). Written for N2.1 on
2026-12-05 from the code: `ServerMessages` (encoding), `RoomManager` (sessions, accounts,
chat, lobby, rooms), `MatchRoom` (one match) and `ChatModeration`. The design behind it is
docs/multiplayer.md; this file is what is on the wire now. When the code and this file
disagree, the code wins and this file is out of date.

## 1. Transport and encoding

- **WebSocket** (`WebSocketServerTransport`), binary frames. `server_main.gd --listen=PORT`
  serves on 127.0.0.1 by default. `listen()` takes `TLSOptions` for `wss://`; a reverse
  proxy that ends TLS works too.
- **One message per frame:** a Dictionary encoded with Godot's `var_to_bytes` and decoded
  with `bytes_to_var` with objects **not** allowed, so Vector3s and floats cross exactly and
  nothing executable can.
- Every message has `"v"` (the protocol version, 1) and `"type"`. Frames over 256 KiB
  (`ServerMessages.MAX_BYTES`), anything that isn't a Dictionary with a type, and other
  protocol versions are refused with an `error`.
- Requests get their replies in order. The server never blocks: a room waiting for an
  answer just stops until it comes.

## 2. Session

1. The client's first message must be `hello`. Anything else gets
   `error {reason: "say hello first"}`.
2. `hello {protocol: 1, timeline: MatchTimeline.SCHEMA_VERSION, token?, have?}`.
   Both versions must match the server's, or `error {reason: "version mismatch: …"}`.
3. The reply is `welcome {protocol, token, resumed}`. Keep `token`: a later `hello` with it
   on a new connection takes the same session back (`resumed: true`). Then, for each room the
   session is seated in, the server sends `room` and the timeline events the client is
   missing; `have` is {room code: number of timeline events the client already holds}.
4. A dropped connection keeps its session and its seats; the AI covers the seats until the
   session comes back. A session left disconnected for 24 hours
   (`RoomManager.SESSION_EXPIRY`) is forgotten: its token no longer resumes it.

## 3. Messages from the client

| Type | Fields | Replies |
| - | - | - |
| `hello` | `protocol`, `timeline`, optional `token`, `have` | `welcome`, then `room` and `events` for resumed rooms |
| `register` | `name` (3–20 of A–Z, a–z, 0–9, _), `password` (8 or more) | `registered {name}` |
| `login` | `name` and `password`, or `account_token` | `logged_in {name, token, expires?}` |
| `invite` | `team` (a lobby key, §5), `ranked` (bool) | `invite {code}` |
| `accept` | `code`, `team` | `room {room, slot, team_names}` to both players |
| `create_room` | `seed` | `room {room, slot: ""}` (a room with teams from the seed; nobody seated) |
| `join` | `room`, `slot` ("a" or "b") | `room {room, slot, team_names}` |
| `command` | `room`, `command` (`MatchCommand.to_dict()`) | `command_result {room, problem}` ("" when accepted) |
| `answer` | `room`, `answer`, `key` (the decision's) | the match plays on: `events`, `decision`, `match_end` |
| `advance` | `room` | with a decision clock: "ready"; without one, the match plays on |
| `chat` | `room`, `phrase` or `text` | `chat` to the other seats |
| `report` | `about`, `reason`, optional `room` | `reported {}` |
| `kick`, `ban` | `account`, `seconds` (ban; default for ever) | `done {action, account}`; admins only |

Any refusal is `error {reason}`, a sentence meant for the player. Unknown types get
`error {reason: "unknown message type '…'"}`.

## 4. Messages from the server

| Type | Fields | When |
| - | - | - |
| `welcome` | `protocol`, `token`, `resumed` | after `hello` |
| `error` | `reason` | a request refused |
| `registered`, `logged_in` | `name`; `token`, `expires` | accounts (N3) |
| `invite` | `code` | an invite made; give the code to the opponent |
| `room` | `room`, `slot`, `team_names` | seated in a room (or the room made) |
| `events` | `room`, `events` (`TimelineEvent.to_dict()` each, in order) | the timeline grew; each client gets only what it hasn't had |
| `decision` | `room`, `request`, `key` | the match waits for this client's in-rally choice (M7b); asked again on each advance until answered, so answer with its `key` (a repeated answer is ignored) |
| `command_result` | `room`, `problem` | after `command` |
| `match_end` | `room`, `sets` ([a, b]) | the match is over |
| `chat` | `room`, `from`, `text`, `phrase`? | a line from the other seat |
| `reported`, `done` | — ; `action`, `account` | moderation |

## 5. Lobby and rooms

- **Teams** in the lobby are keys into the server's world: `club:<club id>` or
  `national:<nation id>`. Uploaded squads (`TeamUpload`, N7) are checked and priced on the
  server; the lobby screen that sends them is N7.1.
- **Invites:** `invite` gives a six-character code (letters and digits without 0, O, 1 and
  I). The opponent sends `accept` with the code and a different team; the host plays as "a",
  the guest as "b". A ranked invite needs both players logged in; the result goes to the
  ladder (N8) when the match ends. Players who block each other can't see each other's
  invites.
- **Playing:** between rallies, players send `command`s for their own team only. The match
  advances on `advance`, or by itself with a decision clock (N4): it plays the next rally
  when both seated players are ready or the clock runs out, and an accepted timeout stops the
  clock for its length.
- **Chat:** set phrases (`ChatModeration.PHRASES`) always; free text up to 200 characters
  only when the server turns it on. Muted and blocked players' lines aren't delivered.

## 6. Not yet

- No protocol version negotiation: client and server must match exactly.
- No lobby chat outside rooms, no word filter, no admin tools for reports (N14.1).
- Spectators, live shouts and match speeds are later chunks (docs/multiplayer.md §7).
