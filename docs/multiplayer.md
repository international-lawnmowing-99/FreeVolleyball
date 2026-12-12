# FreeVolleyball — Multiplayer

Planned 2026-12-02 from a question-and-answer session (decisions 29–38). Multiplayer is built **late**, after Phase 7 and the save/performance work in Phase 8 (though the server-side logic of N0–N4, N7, N8 and N14 was built early, on 2026-12-03), but the multiplayer seams in ROADMAP.md apply **now**, to the chunks they name, so nothing built in the meantime blocks it.

## 1. What multiplayer means here

Three modes, in build order:

1. **Head-to-head match.** Two managers play one match against each other, online. Teams come from a shared world (clubs or nations), a manager's career club on that server, or a **custom team built on a points budget** from any world (the default world, the server's world, or a squad uploaded from either player's saved game). Before the match the two sides can agree to **clear injuries** and, separately, to **clear form**, to even things up. Matches can count towards a **ranked ladder**.

2. **Shared career world.** Several managers each take a job (club or national team) in one world, like a Football Manager network game. Every other job is held by an AI manager (E4). Human clubs meet in the same leagues and cups.

3. **Async league.** The same shared world, played over days or weeks. Managers log in when they like and leave orders. The world advances when the league's admin says so (section 5).

Players can be **strangers** (public servers), so the design assumes any client may be modified. Clients run on **desktop, web and mobile**.

Not planned: hotseat (several people on one computer), a server clock that advances the world on a timer, and free-text chat on public servers.

## 2. Architecture: the server owns everything

```
 client (desktop / web / mobile)            server (headless Godot build)
 ┌────────────────────────────┐  commands   ┌──────────────────────────────────────────┐
 │ UI · replay player (R2–R5) │ ──────────▶ │ validate ▶ command journal ▶ simulation  │
 │ holds only its own view    │ ◀────────── │ per-manager views, fog of war filtered   │
 └────────────────────────────┘  views and  └──────────────────────────────────────────┘
                                 timelines
```

- **The server is a headless export of this same project.** It runs the simulation exactly as single player does. One server process hosts several *rooms*: head-to-head matches and career worlds.

- **Clients are thin.** They send commands (M7's `MatchCommand` and its world-level equivalents) and receive *views*: the slice of the world their manager is allowed to see, plus match timelines (R1) streamed event by event. A client never simulates anything that decides an outcome. This is the "graphics only read records" rule (the architecture rules in ROADMAP.md) stretched across a network.

- **Why not lockstep?** Lockstep is the classic approach for deterministic games: every machine runs the same simulation and only commands are exchanged, which saves bandwidth and server load. It is the wrong fit here for three reasons. (a) Every client would hold the whole world, including the opponent's hidden data (scouted attributes, standing orders, the hidden timeout effect), and the code is GPL, so a modified client could simply read it. (b) Strangers need a referee that no player controls. (c) Determinism across machines isn't guaranteed: browser (WebAssembly), ARM phones and x86 desktops can differ in the last bit of `sin`, `exp` or `pow`, and one bit is enough to make two worlds drift apart. Determinism still pays off on the server, where one machine replays its own command journal (below).

- **Command journal.** The server records every accepted command with its *logical position* (date, match ID, set, rally, decision index), never the wall-clock time it arrived. A world is its last save plus its journal: replaying the journal from the save must give the identical world (F6's determinism, extended). This gives crash recovery, audits of disputed results, and bug reports that reproduce exactly.

- **Transport: WebSocket over TLS (`wss://`) everywhere.** Browsers can't open raw UDP connections, so one WebSocket server serves desktop, web and mobile alike. A manager game sends little data (a rally's timeline is a few kilobytes) and doesn't need UDP's low latency. Use Godot's `WebSocketPeer` with our own small, versioned message protocol rather than Godot's high-level RPCs, which are tied to node paths in the scene tree (against sim rule 1) and expose more surface than a public server should. Decode with `JSON` or with `bytes_to_var` *without* objects (never `allow_objects = true`), cap message sizes and rate-limit each connection.

- **Hosting: both.** Anyone can run a **community dedicated server** (one download, one command). Optionally an **official server** run by the project adds accounts and a global ranked ladder. Community servers can register with an optional public server list; players can also join by address or invite code. Each server's admin is trusted for that server's rooms. A server needs a TLS certificate for web clients (Let's Encrypt or a reverse proxy); the server guide (N13) covers this.

- **Versions.** Client and server compare protocol and timeline (R1) versions in the handshake and refuse to pair if they differ.

## 3. Seams to keep now

The eight seams are rules that apply to today's work, so they live in `ROADMAP.md` (architecture rules, "Multiplayer seams"). They cost little now and are expensive to retrofit.

## 4. Matches between two humans

- **Live, with a decision clock.** Both managers watch the same streamed timeline. Between rallies each can submit commands (subs, timeouts, tactic changes) until a short decision clock runs out (default about 10 s, a room setting). This replaces decision 25's "between-rally decisions wait for the player", which stays true in single player. A timeout pauses the clock for its length, as in a real match.

- **Coach shouts during the rally.** A manager can shout an instruction from a **fixed catalogue**: "Use the pipe!", "Go to the middle!", "Tip it!", "Serve short!", "Serve at number 7!", "Watch the pipe!", "Commit on the middle!" and so on. This is the in-rally "arcade" input that M7b's `DecisionProvider` seam was kept open for (decision 10).
  - *Effect:* a shout biases the shouting team's provider at the next matching decision (the setter's choice, the serve plan, a blocker's commitment). How much depends on the athlete (game read, and later composure and chemistry), so it is advice, not remote control.
  - *It is heard.* The opponent sees and hears every shout as it happens, and their players' perception (M3b) can use it: shouting "use the pipe!" tells the blockers where the set is going. The opponent can counter-shout ("watch the pipe!"). Whether to shout is a gamble.
  - *Timing:* the server simulates the rally one decision at a time (seam 3), in step with playback. Clients play about 0.3–0.5 s behind the server, and each decision has a short window for shouts to arrive, so both players get the same chance despite different connection speeds. A shout counts at the first decision whose window it reaches, and the server records it at that logical position (seam 4).
  - *Limits:* a cooldown (one shout per team per rally, as a starting value) and diminishing effect from repeating the same shout.

- **Match speeds** (both managers agree, or the league sets it):
  - **Full:** every rally watched, live shouts, decision clock between rallies.
  - **Quick:** condensed playback (key rallies only, or the rest at high speed). Shouts become an *emphasis* that starts with the next rally and fades over a few rallies, so rallies can be computed whole. Commands only at set breaks, in timeouts, or when a manager calls a pause (limited number).
  - **Instant:** standing orders only (seam 7); both see the result and can watch the replay afterwards.

- **Disconnects.** The team is run by its AI assistant using standing orders until the manager reconnects (with a session token) within a grace period. The match never waits. Phones drop connections often, so this path is normal, not an edge case.

- **Points-budget teams.** The server prices every athlete from their attributes with one public price function, rising in every attribute, and a squad must fit the budget. Squads uploaded from a local save are untrusted: the server re-prices them from the uploaded numbers and rejects values outside the generator's ranges (W2, A4). Because the price rises with every attribute, editing a save to inflate a player only makes them more expensive, so the budget keeps an uploaded team fair. "Clear injuries" and "clear form" are two separate toggles; fatigue always starts fresh.

## 5. The shared career world

- **Seats.** A world has a number of human seats. A new human takes a vacant job or applies for one through the job market (E6). Every other job is AI.

- **Advancing the calendar.** Each league picks one of:
  - **Ready-up:** every human clicks *continue*, and the day advances when all are ready (or after a ready timeout the admin sets). Best for live sessions.
  - **Admin advances:** the league's admin advances the world, by a day or to a date, for example once a week. This is the async mode: managers log in between advances, leave orders and check results. Automatic deadlines are a possible later addition.

- **Match days.** Every match on a day is simulated on the server, in the background where nothing a human can still do affects it (docs/technical-notes.md §1). A human may watch their own match live (full or quick speed). Two humans who are both online can play their match live (section 4); otherwise it is played from standing orders. Under ready-up, the day ends when every live match has finished.

- **Absence.** A human who isn't there is covered by an AI assistant following their standing orders. After an absence the league sets (in days of real time or in in-game matches), they are sacked and the job goes to the market (E6) for a human or an AI.

- **The server owns the save.** Clients keep nothing authoritative. The admin can export the world, import it into another server, or start a server world from a single-player career save (seam 8).

## 6. Players and community

- **Accounts per server.** A community server keeps its own accounts (name, password hash, session tokens). The official server adds the global ladder. Linking accounts across servers is out of scope.

- **Ranked ladder.** A rating per manager per server (Glicko-2, which copes better than Elo with players who play rarely), matchmaking by rating, and fixed ranked rules: points-budget teams, an agreed speed, no clearing toggles that only one side wants.

- **Communication.** Preset phrases everywhere ("Good game!", the shout catalogue). Free-text chat only on servers whose admin turns it on, for friend leagues. Every player can always mute or block another, and can report to the server's admin, who can kick and ban.

- **Spectators (later).** Read-only viewers of a live match, with a delay so they can't relay standing orders or tactics to the opponent in time to matter.

## 7. Chunks (Phase 9)

Seams are folded into the chunks they name and need no chunk of their own. N0–N4, N7, N8 and N14 have landed (CHANGELOG.md; N4's client, a match from the lobby to the result screen, on 2026-12-11); what is left of N1, N4 and N7 is in ROADMAP.md (N14.1, lobby chat, a word filter and the report tools, landed 2026-12-11). The specs of the chunks not yet started are here.

- **N5. Live coach shouts.** The shout catalogue, the resumable rally (seam 3, from M7b), decision windows and the playback buffer, shouts shown to both sides, the perception hook for the listening team (M3b), cooldown and diminishing effect. *Done:* seeded tests show "use the pipe!" raising pipe sets and "watch the pipe!" raising pipe blocks, and shouts land at the same logical position whatever the simulated lag.

- **N6. Match speeds & standing orders.** Quick and instant speeds, shout-as-emphasis, standing-order editing in the UI (the data comes from seam 7).

- **N9. Shared career world.** Career rooms with seats, joining and applying, per-manager views (seam 5), every Phase 7 action as a command (seam 1), ready-up and admin advance, the server-owned save. Depends on Phase 7, P1, P2, N2.

- **N10. Live career match days.** Concurrent human matches on a match day, live head-to-head between online humans, standing orders otherwise, the day completing when live matches end.

- **N11. Absence, AI cover and vacancies.** The AI assistant from standing orders, the league's absence limit, sacking and handing the job to E6's market.

- **N12. Async leagues.** Leaving orders between advances, admin tools (advance by a day or to a date), a "what happened since you were last here" summary.

- **N13. Server list, official server and server guide.** Optional registration with a public list, join by address or invite code, a guide for running a community server (TLS, backups, updates), and the official server's operations, with its global ranked ladder (N8's ladder on the project's server).

- **N15. Web & mobile clients.** Web export (single-threaded build, `wss://` only), mobile layouts for the management and match screens, and reconnect behaviour when a phone sleeps or changes network.

- **N16. Spectators (later).** Delayed, read-only match viewing.

Suggested order: the server-side logic of N0–N4, N7, N8 and N14 landed early (2026-12-03). Next, after Phase 7 and P1–P2: the rest of N4 (the client playback and result screen landed 2026-12-11; R6.1's panels on the client are N4.1) → N5 → N6 → N7.1, which completes head-to-head for strangers (N8.2, the server saving its accounts and ladder, landed 2026-12-11); then N9 → N10 → N11 → N12; N1.3, N13 and N15 alongside wherever they're needed; N16 last.

## 8. Still open

1. **Shout catalogue and effect sizes.** Which shouts, how strongly each biases a decision, and how much the listening team gains. Calibrate with M10's harness once N5 exists.
2. **Decision clock length** and the number of pauses in quick matches.
3. **The price function** for points-budget teams, and the default budget.
4. **Whether the official server runs at all**, and if so who pays for it and who moderates it.
5. **Notifications for async leagues** (email or push when the admin advances) are out of scope until N12 shows they're needed.
