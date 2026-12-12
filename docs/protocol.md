# FreeVolleyball — Server protocol (version 1)

How a client talks to the dedicated server (`_newhierarchy/server/`). Written for N2.1 on
2026-12-05 from the code (lobby chat, the word filter and the report tools added for N14.1 on
2026-12-11; watched rooms, the `clock` message and the result in `match_end` for N4's client on
2026-12-11): `ServerMessages` (encoding), `RoomManager` (sessions, accounts,
chat, lobby, rooms), `MatchRoom` (one match) and `ChatModeration`. The design behind it is
docs/multiplayer.md; this file is what is on the wire now. When the code and this file
disagree, the code wins and this file is out of date.

## 1. Transport and encoding

- **WebSocket** (`WebSocketServerTransport`), binary frames. `server_main.gd --listen=PORT`
  serves on 127.0.0.1 by default. Web clients need `wss://`: see "TLS" below for the two
  ways to serve it.
- **One message per frame:** a Dictionary encoded with Godot's `var_to_bytes` and decoded
  with `bytes_to_var` with objects **not** allowed, so Vector3s and floats cross exactly and
  nothing executable can.
- Every message has `"v"` (the protocol version, 1) and `"type"`. Frames over 256 KiB
  (`ServerMessages.MAX_BYTES`), anything that isn't a Dictionary with a type, and other
  protocol versions are refused with an `error`.
- Requests get their replies in order. The server never blocks: a room waiting for an
  answer just stops until it comes.

### TLS (`wss://`)

Browsers only open `wss://` from an `https://` page, and anything on a public network should
be encrypted, so a server open to the internet serves TLS one of two ways. The protocol is the
same either way.

**Direct.** Give the server a PEM certificate (the full chain) and its private key:

```bash
godot --headless -s res://_newhierarchy/server/server_main.gd -- --listen=8910 --bind=0.0.0.0 \
    --tls-cert=/etc/freevolleyball/fullchain.pem --tls-key=/etc/freevolleyball/privkey.pem
```

(An exported server takes the same arguments after `--`.) It prints
`listening on wss://…` and refuses plain `ws://` clients. Both flags are needed; a file that
won't load stops the server with an error. The server reads them once at start, so a renewed
certificate (Let's Encrypt's every 60–90 days) needs a restart. A client connects to
`wss://host:8910` with `TLSOptions.client()` (the system's trusted certificates);
`tests/server/tls_test.gd` makes a self-signed certificate at run time and trusts only it with
`TLSOptions.client(cert, "localhost")`. Behind the flags is
`WebSocketServerTransport.tls_from_files()` and `listen(port, bind, TLSOptions.server(key, cert))`.

**Reverse proxy.** Leave the server on plain `ws://` on 127.0.0.1 (the default bind, so it is
unreachable from outside) and let a web server in front end TLS and pass the WebSocket upgrade
through. This suits a machine that already runs one, and the proxy renews certificates by
itself. Caddy (gets and renews a Let's Encrypt certificate for the name, and proxies
WebSockets without extra settings):

```
play.example.org {
	reverse_proxy 127.0.0.1:8910
}
```

nginx (certificate from certbot or similar; the upgrade headers must be passed by hand, and the
read timeout raised, since a room waiting on a slow decision can be quiet for a while):

```nginx
server {
    listen 443 ssl;
    server_name play.example.org;
    ssl_certificate     /etc/letsencrypt/live/play.example.org/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/play.example.org/privkey.pem;

    location / {
        proxy_pass http://127.0.0.1:8910;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 1h;
    }
}
```

Clients then use `wss://play.example.org` (port 443). Behind a proxy every connection comes
from 127.0.0.1; nothing in the server goes by address (rate limits are per connection, bans
per account), so that changes nothing. The proxy route isn't tested here: it is the proxy's
job, and the server sees an ordinary local `ws://` connection, which
`tests/server/websocket_match_test.gd` covers.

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
| `create_room` | `seed`, optional `decision_clock` (seconds, at most 120) | `room {room, slot: "", decision_clock}` (a room with teams from the seed; nobody seated; with a clock, a watched room, §5) |
| `join` | `room` (any case), `slot` ("a" or "b") | `room {room, slot, team_names, decision_clock}` |
| `command` | `room`, `command` (`MatchCommand.to_dict()`) | `command_result {room, problem}` ("" when accepted); an accepted timeout also sends `clock` to the room's seats |
| `answer` | `room`, `answer`, `key` (the decision's) | the match plays on: `events`, `decision`, `match_end` |
| `advance` | `room` | with a decision clock: "ready"; without one, the match plays on |
| `chat` | `room`, `phrase` or `text` | `chat` to the other seats |
| `lobby_join` | — (logged in, not banned) | `lobby_joined {members}` |
| `lobby_leave` | — | `lobby_left {}` |
| `lobby_chat` | `phrase` or `text` (in the lobby) | `lobby_chat` to the other members |
| `report` | `about`, `reason`, optional `room` | `reported {}` |
| `kick`, `ban` | `account`, `seconds` (ban; default for ever) | `done {action, account}`; admins only |
| `reports_list` | optional `status` (`open`, the default; `resolved`, `dismissed`, `all`), `page` (from 0), `page_size` (default 20, at most 50) | `reports {reports, page, pages, total}`; admins only |
| `report_view` | `id` | `report {report, other_reports, banned, banned_until}`; admins only |
| `report_close` | `id`, `status` (`resolved` or `dismissed`), optional `note` | `report_closed {id, status}`; admins only |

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
| `clock` | `room`, `left` (seconds before the next rally), `rally` (rallies played) | a watched room's decision clock started (after each rally) or a timeout stopped it |
| `match_end` | `room`, `sets` ([a, b]), `result` (`MatchResult.to_dict()`: the box score with its set lines) | the match is over |
| `chat` | `room`, `from`, `text`, `phrase`? | a line from the other seat |
| `lobby_joined`, `lobby_left` | `members` (sessions in the lobby); — | after `lobby_join`, `lobby_leave` |
| `lobby_chat` | `from`, `text`, `phrase`? | a line from another lobby member |
| `reported`, `done` | — ; `action`, `account` | moderation |
| `reports` | `reports` (summaries, newest first: `id`, `from`, `about`, `reason`, `at`, `status`, and once closed `closed_by`, `closed_at`, `note`), `page`, `pages`, `total` | after `reports_list` |
| `report` | `report` (a summary plus `context`: `room` and `lines`), `other_reports` ([{`id`, `status`, `reason`}] about the same player), `banned`, `banned_until` (Unix time, −1 for ever, 0 when not banned) | after `report_view` |
| `report_closed` | `id`, `status` | after `report_close` |

## 5. Lobby and rooms

- **Teams** in the lobby are keys into the server's world: `club:<club id>` or
  `national:<nation id>`. Uploaded squads (`TeamUpload`, N7) are checked and priced on the
  server; the lobby screen that sends them is N7.1.
- **Invites:** `invite` gives a six-character code (letters and digits without 0, O, 1 and
  I). The opponent sends `accept` with the code and a different team; the host plays as "a",
  the guest as "b". A ranked invite needs both players logged in; the result goes to the
  ladder (N8) when the match ends. Players who block each other can't see each other's
  invites.
- **Rating periods** (N8.1): the ladder rates everyone once per period (Glicko-2), from that
  period's results. A server sets the length with `--rating-period-days=N` or
  `--rating-period-hours=N` (a whole number, one or the other, from 1 hour to 365 days; anything
  else stops the server with an error). Without either, the ladder keeps its saved length, and a
  new ladder closes periods only when the server's code calls `close_period()`, as before N8.1.
  Timed periods close on the server's own clock (`RoomManager.tick()`'s, never read from the
  system by the ladder): a result goes into the period it was played in, and every period that
  ends is closed in turn (players idle for several grow that much less sure). The dedicated
  server's clock is running time carried over restarts (§6), so a period is so many days of
  the server being up and continues where it was after a restart; a clock that goes back
  anyway (a ladder saved on another clock) starts the current period again. The length and the
  current period's start are saved with the ladder (`RankedLadder.to_dict()`).
- **Playing:** between rallies, players send `command`s for their own team only. The match
  advances on `advance`, or by itself with a decision clock (N4): it plays the next rally
  when both seated players are ready or the clock runs out, and an accepted timeout stops the
  clock for its length.
- **Watched rooms** (N4's client): a room made by `create_room` with a `decision_clock` is
  watched rally by rally (`MatchRoom.watched`). Nothing is played until both seats are taken;
  the clock starts only once a rally has been played out (not while a seat's in-rally answer
  is awaited; an answer that never comes is retried after the clock's length), and its window
  is the clock plus the time the rally takes to watch at normal speed (from its `rally_start`
  to its last event; clients skip the pause between rallies), so a manager who watches the
  whole rally still has the whole clock. Each start, and each accepted timeout, sends `clock`
  with the seconds left. `advance` means "ready", as with any clock. The game's client
  (`presentation/multiplayer/`) makes rooms this way, the room code standing in for an invite
  code until the dedicated server has teams (N7.1).
- **Chat:** set phrases (`ChatModeration.PHRASES`) always; free text up to 200 characters
  only when the server turns it on (`free_text_enabled` in `moderation.json`, §6). Muted and
  blocked players' lines aren't delivered. The same rules hold in a room and in the lobby:
  - **Lobby** (N14.1): a logged-in, unbanned session sends `lobby_join` and then hears every
    other member's `lobby_chat` while connected; membership belongs to the session, so it
    comes back when the session resumes (§2), and ends with `lobby_leave`, a ban or the
    session expiring. Being in the lobby and seated in a room at once is fine.
  - **Bans:** a banned account can't chat (in a room or the lobby) even on a session that
    logged in before the ban; a ban also takes it out of the lobby.
  - **Flood limit:** at most 5 lines in any 10 seconds from one speaker, rooms and lobby
    together (`ChatModeration.CHAT_LINES`, `CHAT_WINDOW`; first guesses), on the server's
    clock; beyond that, `error {reason: "slow down: …"}`. The transport's 200 messages a second
    per connection still applies to everything.
  - **Word filter** (`WordFilter`): when the data folder has `wordfilter.txt` (§6), each listed
    word in free text is replaced by asterisks of its length before the line goes out. Whole
    words only, ignoring case (a word is a run of letters, digits, `@` and `$`), after a simple
    leetspeak mapping on both sides (0→o, 1→i, 3→e, 4→a, 5→s, 7→t, @→a, $→s): a listed "darn"
    masks "D4RN" but not "darning". Phrases are never filtered. Account names, which every
    chat line carries, are checked at `register`: a name with a listed word as one of its
    underscore-separated parts, or as the whole name without underscores, is refused ("that
    name isn't allowed on this server"). No list means no filtering, the default.
- **Reports** (N14.1): `report` keeps who reported whom and why, the room named, and as
  context the last 10 chat lines between the two (either way, any room or the lobby, from the
  server's memory of its last 200 lines), each with `where` (a room code or `lobby`), `from`,
  `text`, `phrase`?, `at` and, when the filter masked it, `raw` (what was typed). Each report
  has an `id` and a `status`, `open` until an admin closes it as `resolved` (acted on) or
  `dismissed`, with an optional note; a closed report can't be closed again. Admins read them
  with `reports_list` and `report_view` and close them with `report_close`; anyone else gets
  `error {reason: "only an admin can read reports"}`. Reports, their status and notes are
  saved in `moderation.json`.

## 6. Server data and clock

A listening server keeps its accounts, ranked ladder and moderation (admins, bans, reports) in
a data folder, `--data-dir=PATH` (default `user://server/`: on Linux,
`~/.local/share/godot/app_userdata/FreeVolleyball/server/`). `ServerStore` holds them:

| File | Holds |
| - | - |
| `accounts.json` | `AccountStore.to_dict()`: names, salted password hashes, hashed login tokens, mute and block lists |
| `ladder.json` | `{"clock": seconds, "ladder": RankedLadder.to_dict()}` (the matchmaking queue is not kept: nobody in it is still connected after a restart) |
| `moderation.json` | `ChatModeration.to_dict()`: free text on or off, admins (lower-case names), bans, reports (with their ids, status and notes) and the next report id |
| `wordfilter.txt` | The admin's word list for free text (§5): one word per line, `#` comments and blank lines ignored. Read at start (a changed list needs a restart), never written; no file, no filtering |

Each is a JSON object `{"format": "freevolleyball-server-<name>", "version": 1, "data": …}`.

- **Start.** A missing folder is made, and a missing file starts that part fresh (a new
  server has none). A file that is there but can't be used (not JSON, another file's format, a
  newer version, a field of the wrong type) stops the server with exit code 1 and a message
  naming the file; nothing is overwritten. Fix the file, restore it from a backup, or move it
  aside to start that part fresh. An admin can edit `moderation.json` (for example to name
  admins) while the server is stopped.
- **Saving.** After every change (a registration, a login, a report, a ban, a ranked result, a
  rating period closing or the period setting changing), every 60 s (`ServerNode.SAVE_INTERVAL`)
  and when the server quits cleanly. Each file is written to `<name>.tmp` and renamed over the
  old one, so a crash mid-save leaves the old file whole (a leftover `.tmp` is ignored). Godot
  quits at once on SIGTERM or Ctrl-C without a last save, so a server stopped that way loses
  at most the last minute of its clock; changes are already saved. Back the folder up by
  copying it.
- **Clock.** `ServerClock`: the reading saved in `ladder.json` plus the time since this start.
  It counts only the server's running time (days it is down don't count) and never reads the
  date, so changing the machine's clock can't close or reopen a rating period. Rooms, session
  expiry and rating periods all run on it through `RoomManager.tick()`. Login tokens and bans
  keep using the system's date (Unix time), as they did, so a token expires 30 days after it
  was issued whether or not the server ran.
- Rooms, sessions and invites are not saved: a restart ends matches in progress (a ranked match
  unfinished at a restart is not rated) and sessions must log in again with their account
  token.

## 7. Not yet

- No protocol version negotiation: client and server must match exactly.
- Room codes are sequential (`R0001`), so anyone connected can take a free seat in a room made
  with `create_room`; invites (random codes) need the server's world (N4.2).
- No message for the ranked matchmaking queue (N8's `RankedLadder` has the queue; N4.2).
- The dedicated server has no world yet, so its lobby has no teams to invite with (choosing a
  team from a server's world or an upload is N7.1); ranked play on it waits for that.
- No official server with a global ladder (N13).
- Report tools are messages only: there is no admin screen yet (a client's job). Uploaded
  squads' team and athlete names will need the word filter when the lobby takes uploads (N7.1).
- Spectators, live shouts and match speeds are later chunks (docs/multiplayer.md §7).
