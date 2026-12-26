# Ipsum — language of the future: research notes

Research commissioned Dec 5, 2026 ~20:25 EST. Alethey: don't just remove variables (that's going back to Forth); add something that makes Ipsum shine and be the language of the future. Four subagents thinking through parts; this file collects their reports for the synthesis and proposal.

## Subagent 4 — Self-explaining presentation (completed Dec 5 ~20:26 EST)

How the trace is generated so it matches the real stack:
- Trace is a byproduct of the one real run, produced by the runtime itself, never by a separate simulator.
- Instrumentation at the point of mutation: the eval loop records a step record immediately after each verb executes, in the same code that performed the operation. The record cannot describe a different operation than the one that ran.
- One run, not two. The program runs once with tracing on; the trace is emitted as a side effect, describing the run that produced the actual effects.
- Each step records: step number, source position, token/verb, stack before, stack after, any effect (say output, file write). Values are immutable, so a snapshot is faithful.
- The renderer never simulates. It is a pure formatter of the trace file. It can only do fixed, reversible formatting (group repeats, collapse a section, hide full stack behind a summary). The full step list is always underneath.

Example presentation for `"car" dup dup dup dup 5 gather say`:
- Glosses are fixed, defined with each verb in the language definition (dup = "copy the top value"), so the words mean the same thing every time.
- Repetition grouped: four `dup` steps become one line `dup ×4`.
- Effects shown as effects: the `say` step shows printed output prominently.
- One-line summary at the end, assembled from fixed glosses: "made five cars, gathered them into a list, and printed it."

Accuracy guarantees (four independent mechanisms):
- Same run, same code path.
- Deterministic re-run: trace header carries SHA-256 of program, SHA-256 of input, checksum of trace. Re-running must reproduce the identical trace.
- Step-by-step verifiability: every step has (stack before, verb, stack after); any single step can be checked in isolation against the verb's definition.
- Pure renderer, fixed glosses: neither can add facts.

Honest limit: the guarantee is as strong as the runtime's honesty about its own state. What makes it trustworthy is that the record is reproducible and each step is independently checkable.

Usability rules (five fixed rules, not a raw dump):
- Group and collapse (repeats, block calls as sections).
- Show deltas, not the whole stack every time; full stack available underneath.
- Effects first (output, file writes, database stores are the headline).
- Render values as themselves, summarised (long collections summarised with expandable detail; fixed rendering rule so it cannot hide a value that matters).
- Plain-language summary built from fixed glosses, not AI-invented prose, so it cannot add claims the trace does not support.

## Subagent 1 — Research landscape (completed Dec 5 ~20:27 EST)

Surveyed seven ideas; five strongest for human-machine understanding.

1. **Proof-carrying code / machine-checked proofs — strongest.** Code ships with a machine-checkable proof it satisfies a stated property; receiver needs only a small trusted checker. Real: CompCert, seL4 (~20 person-years for ~8,700 lines of C), Lean 4 mathlib ~293,000 theorems; DeepMind AlphaProof + AlphaGeometry 2 scored 28/42 at IMO 2024 (silver standard, Nature Nov 2025). Helps mutual understanding: replaces "trust me" with "check this." Caveat: a proof only guarantees what its spec says; a 10,000-line proof is no more understandable than the code.
2. **Live programming — strongest fit for shared ground truth.** Every edit re-runs the program immediately; results visible continuously. Real but unevenly adopted (Smalltalk, Bret Victor 2012 demos, notebooks, hot-reload; Eve wound down 2018). Example: Hazel (hazel.org) — live functional environment, typechecks/runs/shows values for even incomplete programs with typed holes; POPL 2027 paper on explaining why an expression has its type via a minimal program slice. Helps: human and AI both see the same resulting state immediately. Caveat: liveness shortens feedback but does not create understanding by itself.
3. **Spec-driven / human-AI collaborative programming — real and deployed now.** Human states intent in a durable written spec before code exists; AI implements and tests against it. GitHub Spec Kit, AWS Kiro, OpenSpec all shipped 2025; study mined 470,795 spec files across 73,030 public repos, almost all first committed in 2025. The spec is a human-readable, machine-readable meeting point. Caveat: natural-language specs are ambiguous and decay when they include implementation detail.
4. **Data provenance and lineage — real, most immediately deployable.** Every value carries a record of where it came from and how it was derived. Mature in data engineering (Buneman 2001, Green-Karvounarakis-Tannen 2007, W3C PROV; SIGMOD provenance tutorial 2026). Example: OpenLineage (v1.53-1.54, 2026) — Airflow, Spark, dbt, Flink, Trino emit runtime lineage events; consumed by Snowflake, Databricks, Google Cloud. Helps: "where did this number come from?" gets a checkable answer. Caveat: lineage shows derivation, not reasoning — a receipt, not an explanation. Fine-grained value-level provenance at scale is still expensive; classical taint tracking breaks when an LLM paraphrases.
5. **Explainable programming — most directly relevant, but earliest.** Programs that explain themselves in human-readable terms. Real research, small-scale: Knuth literate programming (1984), revived because LLM agents need legible codebases. Example: Nazari et al. "Generative Explanations for Program Synthesizers" (arXiv:2403.03429, Mar 2024) — verifier plus second LLM checks proposed explanatory names, raising explanation accuracy from 24% to 79% in user studies. Caveat: LLM-generated explanations can be plausible but false; explanations need verification, not just generation.

Did not make the cut:
- Reversible computing — borrow the debugger, not the language. Janus is real but academic and would over-constrain Ipsum (every op must be invertible). Practical side is real: rr time-travel debugging (v5.10.0, Oct 2026). Worth borrowing as a replay/debugging tool, not as language design.
- AI-native languages — weakest fit as usually pitched. Infrastructure half is real (constrained decoding: Guidance/llguidance, SGLang, XGrammar-2; adopted by xAI, Databricks, DeepSeek). Language half is mostly 2025-2026 solo/small-team proposals with unverified token-saving claims; token-efficiency optimizes for the machine at the human's expense, which works against mutual understanding. Salvageable part: structured, machine-checkable feedback (e.g. Vercel Labs' Zero, compiler emits only structured JSON diagnostics).

The honest gap across all of them: none yet solves **verification of intent** — making sure the human's stated intent and the machine's executed behavior actually match. That is the open problem Ipsum is positioned to address.

## Subagent 2 — Core innovation (completed Dec 5 ~20:30 EST)

**Recommendation: every value in Ipsum carries its own history (provenance-carrying values).** A value is never bare: payload + lineage. Lineage is a small, immutable, runtime-created record of how that exact value came to be — which verb made it, from which inputs, at which step. The machine attaches it at the moment of creation. No one writes it, no separate log holds it, no AI description substitutes for it. One new verb, `where?`, asks any value where it came from; the answer comes from the runtime's own record. This is the one innovation. It passes all three constraints and aims directly at his goal: a language whose results can be trusted by humans and machines without taking anyone's word for it.

Explored with three subagents in parallel, one per candidate. The other two candidates were inherent legibility and reversibility, and portable fully visible state. Both are real, but neither is THE one.

How it works:
- Representation: internally a value is (payload, lineage), lineage is a node {verb, step, parents, note}. verb is the verb that created it; a literal typed by a human has verb literal. step is the runtime's global step counter. parents are the lineage nodes of the inputs. History is a DAG, not a copied-out tree: shared ancestors stored once, pointed to many times. note holds facts the verb observed (for fetch, the URL; for open, the filename). Facts, not commentary. The user never writes lineage; there is no syntax for it.
- Verb by verb: dup makes a new node (dup, parents: the source lineage) — the copy is a new value with its own copy-event, sharing the same origin underneath. swap makes no new node. +, is, more, less make a node with both inputs as parents. gather makes a node with each gathered element as a parent; elements inside the list keep their own lineages. get keeps the element's own origin and adds the fact it was extracted from this list at this step. call and if add wrapper nodes. read/fetch create origin nodes with the source as the note — where outside data enters history, honestly labelled as external. store serializes the lineage with the row as a hidden sidecar field, not a user column, so a row fetched tomorrow still answers where it came from. find's result lists the predicate-block lineage and each matching row. say creates no value, so no lineage.
- Arithmetic case: `5 3 +` — 5 is literal step 1, 3 is literal step 2, 8 is +, step 3, parents [5, 3]. The 8 does not remember being 5 or 3; it remembers being made from them. Lineage is a record of construction, not a claim that the result is its inputs.
- The asking verb: `where?` leaves the value on the stack and pushes a text description of its lineage on top; `say` prints it. The description itself gets a one-node lineage (where?, parents: the target's lineage root), so asking about an answer gives a meta-answer, not an infinite regress.
- Travel rules: duplicated — lineage travels with the copy. Gathered into a list — the list gains a gather node, elements keep theirs. Stored in a database — lineage serialized alongside the payload and rehydrated on retrieval. Passed to a verb — the verb reads the payload and writes a new lineage node for its result. Lineage is never silently dropped; a verb either preserves it via parents or explicitly wraps it.

What it looks like in use (five cars):
```
"car" dup dup dup dup 5 gather
where?
say
```
Output: 5 cars, made by gather at step 7, from 5 values: "car" copied by dup at steps 2-5, and "car" (original); all from "car" typed by human at step 1. It does not claim five independent cars were typed; it honestly shows one typed car copied four times.

Cars database (stronger demo): after find, `where?` says 2 cars found, made by find at step 10 using { 1 get "red" is }, from rows stored by store at steps 4 and 8, from ["car" "red" 4] typed by human at step 3 and ["car" "red" 2] typed by human at step 7, in "cars.db" opened at step 2. And "why is this car in the list?" is one verb on one element: `0 get where? say` traces it back through get, find, store, to the human-typed literal.

Why it helps humans and machines understand each other:
1. A shared, checkable ground truth. When the agent says "these are the red cars," the human does not take its word, re-run the program, or trust a summary. He asks the value. Both parties query the same lineage from the same runtime. The agent can interrogate values to check its own work the same way.
2. Verification becomes inspection, not re-execution. The result itself carries its audit trail. A stored row, a computed number, a fetched record each arrive with history attached, even days later, even after being copied, gathered, stored, and retrieved. The evidence travels with the claim.
3. It answers "how did this come to be?" without pretending to answer "why did you do it?" That limit is a virtue. Provenance records mechanism (which verb, which inputs, which step), not intent. A find with the wrong predicate faithfully records the wrong predicate. Provenance proves the process; it does not bless it.
This answers the trust problem he raised about stack presentations at the level of the value itself rather than a presentation layer. A separate trace or presentation can drift from the values; intrinsic provenance cannot drift from the value, because it is part of the value.

Why it is forward-looking, not a throwback: what current languages do about "where did this come from?" — debuggers reconstruct execution while the program runs, under a debugger, and the history is gone when the program ends; logging is a separate, manually written, opt-in story about the run that can lie or drift; taint tracking answers one yes/no question; data lineage (Spark, OpenLineage, dbt) tracks provenance at the pipeline/table level, not per-value in general-purpose code; event sourcing is an application-level pattern the programmer must build by hand. None make per-value, always-on, runtime-attached, serializable provenance part of what a value is. The forward-looking analogy: memory safety used to be a tooling concern (valgrind, careful discipline); Rust made it a language property. Auditability is currently a tooling concern (logs, debuggers, lineage platforms); Ipsum would make it a language property. That matters more, not less, as AI agents do more of the running: when the actor is not human, the human's ability to audit a result without trusting the actor's account becomes a primary requirement. A language built for a world of agents acting on a human's behalf is a language of the future; a language that merely removes variables is a language of the past.

Honest weaknesses, and the bound it must ship with:
- Memory cost: every value creation allocates one lineage node. Total lineage storage is O(number of creation steps), paid on every run, not just when someone asks where?. DAG sharing helps for dup/gather but not for genuinely new values.
- History grows without bound: a long-lived accumulator in a loop — each + adds a node whose parent is the previous sum's node, so after a million iterations one value's lineage chain is a million nodes deep. The bound: full DAG in-session, with collapse-to-summary (with a hash of the full chain, and the collapse itself recorded as a node) past a stated depth, so a value never pretends to have full history it does not have. Hash-chained nodes for stored values. where? rendering deduplicates the DAG and caps depth/width.
- Performance: constant-factor overhead per verb (allocation + pointer writes + GC pressure). Small per step, real in a tight loop. No off-switch: values created while provenance is off would have no history, and the human could never know which values were trustworthy. Keep it always-on and pay the cost.
- Trust ends at the runtime's custody boundary: inside the runtime, lineage is trustworthy because the runtime attaches it and no verb can forge it (there must deliberately be no verb to invent lineage). Once a row is stored, an external program can edit the payload or the lineage sidecar. A hash chain lets tampering be detected if the root hash is checked against an independent copy, but if the attacker rewrites the whole chain, detection needs something outside the value. Intrinsic provenance solves trust between human and agent inside Ipsum; it does not solve trust between Ipsum and a hostile database.
- It records mechanism, not meaning or correctness: it tells you the predicate was { 1 get "red" is }; it does not tell you that was the right predicate, or that a typed "reed" was a typo. Garbage in is faithfully recorded as garbage in. It localizes errors; it does not prevent them.
- It is invisible until asked: where? is the only visible surface. In a demo, Ipsum looks like any other stack language until someone interrogates a value. Its shine is latent — it shows in audit, not in expression.
- Name-like creep: step numbers and hashes are read-only fingerprints, not handles; the user never types one to fetch a value. But humans will start referring to values by their history ("the 8 from step 3"). Keep hashes out of the default rendering; show only verbs, values, and steps.

Verdict against the constraints: (a) No variables or names — lineage is attached by the machine, never written by the user, never used to retrieve a value. Clean pass, provided no verb is ever added that lets code address a value by its lineage. (b) Helps human-machine understanding — yes, directly; it aims at the goal itself. (c) Not done well by current languages — largely yes; the pieces exist externally and optionally, none as a per-value language property. Strong enough to be THE one innovation, with one qualification: it is a trust innovation, not a power innovation. It adds no new computation, makes no program shorter, and lets you express nothing you could not express before. Its value is entirely in auditability. If he wanted Ipsum to do new things, it would be weaker than it looks. For his actual goal — verification and mutual understanding — it is the right one.

The other two candidates, and why they are not THE one:
- Inherent legibility and reversibility (runtime-generated trace as a list value on the stack; verbs trace, undo, redo, back, again, where?, show, step; any step rewindable). Clean on (a), strongest of all three on (b). But weaker on (c): time-travel debugging (rr, Elm's debugger), event sourcing, and immutable logs already do the pieces; this relocates and universalises an existing idea rather than inventing one. And reversibility breaks exactly where real programs touch the world: undo restores the stack but not the database (a store stays stored), not the network (a fetch stays sent), not a sent message or a charge. The honest statement: "any step's effect on the stack can be undone; a step's effect on the world can only be undone if the world cooperates, and the trace tells you which is which." Disposition: build it anyway as the foundation, not the star. Every Ipsum will need a trustworthy trace regardless of which innovation is chosen, and provenance rides on the same machinery. It is the stage on which provenance performs.
- Portable, fully visible state (the whole running state is the stack plus files, so a snapshot is an ordinary list [stack, continuation-blocks, open-files]; verbs snapshot, resume, freeze, thaw; a frozen program can be inspected, edited as data, moved to another machine, and resumed exactly). Clean on (a) — arguably the most variable-free option — and strong on (c) (CRIU is an opaque binary blob, pickle cannot move closures or open files, Temporal replays history rather than moving state, Erlang keeps state hidden per-process). It serves long agent work across machines and lossless handoffs directly. But it is an infrastructure innovation, not a linguistic one, and its hard edges are heavier: the snapshot references files that must travel with it; live network connections cannot freeze; the same snapshot resumed twice forks reality (side effects happen twice) unless verbs are idempotent or an effect journal exists; a snapshot is a memory dump containing any secret on the stack; resuming an untrusted snapshot is arbitrary code execution, so snapshots need signing. Disposition: a later step, after the language exists. It converts the throwback into durable, portable execution for agent work, but it does not itself answer the understanding goal as directly as provenance does.

Recommended shape: build provenance as the innovation, on top of the legibility trace as its foundation, and leave portable state for later. Design rules to hold from the start: no verb may forge lineage; where? renders verbs, values, and steps only (no hashes in the default view); full DAG in-session with collapse-to-summary past a stated depth, the collapse recorded as a node; hash-chained nodes for stored values.

## Subagent 3 — Provenance (completed Dec 5 ~20:27 EST)

Every value is a pair: the payload, and a small provenance id pointing into an append-only provenance table. Each entry says how the value came to be: a literal (with position in program text), a verb applied to specific input values (by their ids), or an external entry (a file read or page fetched, with source path/URL and content hash). Verbs that produce a value allocate one new table entry naming their inputs. Verbs that only move values (dup, swap, drop) allocate nothing. Provenance is metadata, not part of the value: equality and printing ignore it. Queried only when asked.

Example `5 3 +`: table has literal "5" (1:1), literal "3" (1:3), `+ [1 2]` step 3. The value 8 carries prov 3. Its history: `["+" [["literal" "5" 1 1] ["literal" "3" 1 3]] 3]`.

Example `"car" dup dup dup dup 5 gather`: the list carries a gather node whose inputs are [1 1 1 1 1 2] — node 1 appears five times (five cars share one origin, the single literal, copied by dup). If the program had written "car" five times, there would be five distinct literal nodes. Provenance distinguishes cases that look identical as plain values — exactly what verification needs.

A value from a file carries a node like `["read" "cars.db" "sha256:9f2c…" step 12]` on top of the store node that put it there. A verdict can be traced to a specific file and content hash.

Storage and carrying:
- A value is (payload, prov-id); the id is one small integer. The table is interpreter-internal, lives beside the stack, not on it — except when a query materializes a history as an ordinary Ipsum list.
- Every verb that produces a value allocates exactly one new table entry (verb name, prov ids of inputs, step number, source span). dup allocates nothing (copy shares the same id). swap moves ids with values. drop discards the id. Copying and moving are free; only real transformation costs a node.
- Lists: a list's prov is its gather node, but elements keep their own prov ids in the list's storage. Putting a value in a list and taking it out preserves its history.
- Blocks and call: a block's prov is the literal node for where it was written. When call runs it, each value it produces gets a call node referencing the block's prov and the input provs — traceable both to the block and to the data.
- External entry: read and fetch create an external node (source, content hash, time/step). store saves the record's prov alongside it, so a later read restores the original history and adds a read node on top. Data read back shows where it was first created, not just where it was last stored.

Query verbs (all pop a value and push an answer, so they compose like any verb):
- `where` — one level only, the short answer. `5 3 + where say` prints `["+" 3]`.
- `history` — the full tree as a nested list, with a depth cap (e.g. 50 levels, beyond which `["…" depth-capped]`).
- `source` — walks to the leaves and pushes the list of external sources the value ultimately came from, e.g. `["cars.db" "sha256:9f2c…"]`. For a pure computation it pushes an empty list.
- Trace mode: a runtime flag. When on, the presentation prints each stack value with its one-line `where` beside it. This is what makes the presentation trustworthy — a readout of the runtime's own table, not a description from an observer's memory.

Would it help trust and verification? Yes, with one limit. It turns "where did this come from?" from a question to the AI's memory into a question to the execution itself. The answer is computed from the runtime's trace, and because Ipsum is deterministic, re-running reproduces the same trace — checkable without taking anyone's word. It catches: wrong input (file path and hash in source), wrong transformation (node names the verb and inputs), stale data (external node carries fetch time and hash), invented values (a value claimed to come from a file but carrying only a literal node is exposed), cases that look identical (five copies of one literal vs five separately written literals). The limit: provenance proves **derivation, not truth**. If the source file is wrong, the trace faithfully shows you derived from the wrong file. It localizes the error to the source instead of the derivation, but it does not make external data true. It also does not prove a verb did what you think it did; you still have to understand the verb. What it removes is the gap between "what I think happened" and "what actually happened" inside the program.

Costs:
- Memory: one table entry per verb application that produces a value, roughly 40-80 bytes. A program doing 1M operations holds ~40-80 MB if nothing is freed. Mitigations: garbage-collect nodes unreachable from live stack values and saved records; run provenance only in tracing/verification mode; or record only boundary nodes (literals, external entries, calls) and reconstruct the rest. For Ipsum's intended use (verification checks, short and I/O-bound) the table stays small.
- Performance: one small allocation plus a few writes per producing verb, roughly 1.5-3x slower on tight numeric loops, negligible on I/O-bound work. dup/swap cost nothing extra. The full-tree query (history) is expensive and only runs on demand, with a depth cap.
- Complexity: the value representation gains one field; every verb must construct a node; equality and printing must ignore provenance. In the assembly seed this would be a serious burden — which is why provenance does not belong there.
- Trace size: a deeply derived value's full tree can be enormous, and shared nodes (a DAG) expand into repeated subtrees when materialized as a list. That is why `where` (one level) and `source` (leaves only) are the primary queries and `history` is capped.

Feasibility — staged:
- Stage 0 (assembly seed): no provenance. The seed stays minimal. Adding a provenance table by hand in assembly would make the hardest part harder, for no benefit at that stage.
- Stage 1 (interpreter written in Ipsum): provenance is added here. The Stage 1 interpreter defines what a value is: (payload, prov-id), and every verb builds a node. No change to the seed needed.
- Stage 2 (compiler): a flag. The compiler can emit provenance-tracking code or omit it. Default on for verification builds, off for production speed. The table becomes a side buffer in the compiled program.
- Fallback (if needed earlier): a library-level version — traced values as [payload history] lists with traced verb variants (+^, etc.). Works but doubles the verb set and is slower; the interpreter-level approach is cleaner.

Bottom line: provenance is feasible, it is the mechanism that makes the stack presentation trustworthy (the presentation reads the runtime's own table), and it directly serves Ipsum's purpose — verification where "where did this value come from?" must have a computed, re-runnable answer rather than a remembered one.
