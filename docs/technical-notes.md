# FreeVolleyball — Technical notes

Advice written with the first roadmap (2026-11-29). Section 1 is the plan for background and threaded
simulation that sim rule 6 in `AGENTS.md` protects; section 2 is the language choice behind
decision 11. Since then P2 added background mode and runs each round's matches on the
`WorkerThreadPool` (G2); background pre-simulation and a per-day time budget are still open (P2).

## 1. Background simulation thread

Yes, a thread can keep simulating while the player clicks around. Determinism makes it safe, as long as the design follows three rules:

1. **Match-local seeds.** Seed each match from `hash(world_seed, match_id)`, not from a shared RNG. The result is then the same whether the match is simulated now, later, or on another thread.

2. **Snapshot in, result out.** A worker gets a frozen copy of its inputs (both squads with their condition, tactics and rules) and returns a `MatchResult` + `MatchTimeline`. Only the main thread applies results to the world, in a fixed order (by date, then match ID). Godot `Resource`/`RefCounted` objects are not safe to mutate from two threads, so workers must never write to shared world objects.

3. **Know what is "frozen".** A fixture can be pre-simulated only once nothing the player can still do could change its inputs. A conservative rule is: pre-simulate fixtures that don't involve the player's teams, up to the next point where the player could affect them (transfer deadlines, national call-ups). Results are only *revealed* when the calendar reaches their day. If the player does something that touches a pre-simulated match's inputs, throw that result away and re-simulate. With fixed seeds, results that don't depend on the change come out identical anyway.

Two other points:

- **Day-to-day dependency.** A team's match on day D depends on fatigue and injuries from its match on day D-n. Pre-simulation therefore runs as a pipeline per team rather than all at once.

- **Within a day,** independent matches are parallel by nature, so use `WorkerThreadPool.add_group_task`. GDScript threading works, but each GDScript thread is still interpreted. A native core (section 2) multiplies the gain.

This matches the GDD's idea of doing the work "in the background while the player isn't spamming the simulate button", but it doesn't need locking. Results are simply applied when the calendar catches up.

## 2. GDScript vs C\#, C++ or Rust

|  | Speed vs GDScript (tight numeric loops) | Pros | Cons |
| - | - | - | - |
| **GDScript** (now) | 1× | Fastest iteration, no build step, all agents and docs know it | Interpreted, slow numeric loops; threads help but each is still slow |
| **C\#** | Often around 5–20× | Mature tooling, unit tests outside the engine, easy threading, value-type structs | Separate .NET build of Godot; web export support historically lagging; GC pauses; mixing GDScript and C\# adds friction. You've ruled it out, and I agree it's the weakest of the three for this project. |
| **C++ (godot-cpp GDExtension)** | Often 10–100× | Maximum speed, first-party bindings, same API as the engine | Manual memory safety, a crash takes down the editor, slower builds and iteration, build per export platform |
| **Rust (godot-rust `gdext`)** | Similar to C++ | Memory safety, `cargo test` without Godot, easy data parallelism (`rayon`), strong fit for a pure deterministic core | Bindings not yet 1.0 (API changes), learning curve, the borrow checker resists object-graph models, build per export platform |


The speed figures are rough orders of magnitude for numeric code. Measure your own loop with the M10 harness before deciding.

**Recommendation:** stay in GDScript, but write the simulation so a port is mechanical when you decide:

- Use plain data with integer IDs instead of object references (this is also what P1 save/load needs).

- Keep the boundary narrow: `simulate_match(inputs, seed) -> (result, timeline)`.

- Avoid engine types inside the core other than `Vector3` and the RNG.

If you go native, I'd pick **Rust** for a standalone `volley_sim` crate with a thin `gdext` binding. The simulation is exactly the kind of pure, testable, parallel core where Rust's safety and `cargo test` pay off, and the GDScript version becomes the reference implementation. Port only the hot loop (the rally engine, possibly athlete generation), not the management layer. Godot's `RandomNumberGenerator` is based on PCG32. If the Rust side reimplements the same generator and float conversion, the two versions should give identical results for the same seed, which makes validating the port exact rather than statistical. Verify that early.
