# Fuzzy matching benchmark (rank 943)

The nine production functions and all original comments from
`crates/fuzzy_nucleo/benches/match_benchmark.rs` are translated at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The exact directory, filename and query-word arrays are retained. Query generation
uses the original initial seed, wrapping u64 multiplier/addition, high-bit shift,
and successive generation order of the one-, two- and four-word query vectors.
Candidate IDs, directory/filename cycling and conversion to the older fuzzy
candidate shape are unchanged. Existing `fuzzynucleostrings` constructors and
`fuzzymatcher` character bags implement the sibling candidate setup.

`PathCorpus` replaces the Rust benchmark's intentional `Box::leak` with a shared
immutable Arc owner. Each candidate batch retains that owner once and stores
indexes/character bags; borrowed paths remain tied to the batch/corpus lifetime.
The generated paths are normalized Unix-relative paths by construction. Native
matcher adapters convert those views to their RelPath representation. There are
no per-path string copies during candidate-batch setup. This is a deliberate
ownership/lifetime adaptation; it does not claim identical allocation costs to
the Rust benchmark.

`bench_string_matching` creates dispatcher seed zero, cloned background and moved
foreground dispatcher ownership, and an initially false shared cancellation
flag. It creates the 200 queries per arity and all 18 engine/size cases in their
original three groups. Each engine/size case has its own query counter. The
Nucleo case remains Ignore with other defaults; the fuzzy call preserves
`smart_case=false`, `penalize_length=true`, and the candidate-count limit.

`bench_path_matching` creates the three retained corpora once, preserves ASCII-only
capitalization of the first character of each whitespace-delimited word, and
registers all 36 cases across the six original groups. Nucleo smart groups use
Smart case. The older fuzzy matcher still receives `smart_case=false` even in
the capitalized query groups, matching the source. Worktree zero, absent root,
Unix path style, default Nucleo limits, and fuzzy size limits are explicit.

`CriterionHost` owns measurement and receives the original SmallInput batch
policy. It must call `setup` outside the timed region and `run` inside it.
String setup only selects the next cyclic query; path setup additionally builds
the candidate batch. Setup results retain their query owner. Timed string calls
borrow candidate/query storage and cancellation and transfer a cloned background
executor; the foreground operation must block until matching completes. Timed
path calls consume the prepared candidate owner. The host black-boxes and drops
the real matcher output. No durations, scores or throughput are invented.
The timed string wrapper explicitly destroys its original local `QueryInput`
after the borrowed matcher call, including errors. This avoids the current
compiler retaining a heap-promoted by-value input. A strong-count regression
verifies that both successful and failed calls release the setup query owner;
generated C confirms destruction of the original Arc.

`MatcherHost` supplies missing GPUI executors and native matching entry points.
Native handles have final-release callbacks; background/foreground creation must
retain the consumed dispatcher dependency. `MissingMatcherHost` and
`MissingCriterionHost` return explicit errors. These contracts compile and permit
attachment to actual benchmarking libraries, but this batch does not supply
Criterion or native Nucleo itself.

Behavior tests check known deterministic sequences, corpus cycling, candidate
conversion, retained paths, capitalization, cyclic query state, every group and
case, options and setup/timed call ordering. Their fixture host records no timing
results and does not claim to test native matching quality. Imported ownership
fixtures accept borrowed corpus reads and reject moved corpus reuse and a path
reference escaping its owner.
