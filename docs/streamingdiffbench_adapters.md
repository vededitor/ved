# Streaming-diff benchmarks (rank 946)

All ten source functions are translated. The four fixture names, sizes, patterns,
seeds, identifier word list, random-range requests and generated Rust source
strings are unchanged. Local rewrites preserve every branch; scattered rewrites
keep the intentionally synthetic `updated` and `black_box_value` substitutions;
helper insertion preserves the shifting index schedule.

`SeededRng` is the explicit missing `rand::rngs::StdRng` boundary. Native callers
must supply the same upstream rand version and uniform-range semantics for
byte-identical seeded fixtures. No substitute RNG is presented as StdRng.
The behavior tests use a deterministic lower-bound test adapter and assert the
exact range requests, seed schedule and template strings.

`Criterion` supplies actual sampling, throughput accounting, SmallInput batching,
timing and black-box barriers. The code calls the existing `streamingdiff`
implementation. In the push benchmark, diff construction is untimed while
chunking, pushes, counting and diff cleanup are timed. In the finish benchmark,
construction and pushes occur during setup and only finish/result destruction
is timed. Default fixture orchestration is tested without taking expensive
performance samples; small executable fixtures test both real diff paths.

`TextChunks` retains an Arc of immutable `Text` and owns the byte ranges.
`at` returns an owning `TextChunk`, which retains the same Arc. Neither creation
copies string bytes. A chunk can therefore outlive both its parent collection
and the original text handle. The public API exposes only lengths and owned
string copies; no borrowed slice can escape or remain after its owner moves.
The benchmark's private `push_new` helper borrows bytes only for the duration of
the existing diff call. A private non-owning string header points into the Arc
allocation; its custom destructor releases the Arc and never frees the interior
pointer. No allocated borrowed header escapes or leaks. This safely extends the source lifetime compared with
Rust's vector of borrowed strings. The current compiler did not reject a moved
source borrowed through a returned aggregate or a slice accessor, so the port
uses ownership rather than depending on those checks. Controls cover a borrowed
chunk-owner move, consuming chunk and fixture moves, and a positive owning chunk that survives both original owners. A final
strong/weak count test proves the last chunk actually releases the bytes.
Fixture cloning still makes independent string storage.

A chunk extends past its byte budget to the next character boundary; empty input
produces no chunks. The input must be valid UTF-8, as guaranteed by Rust `str`.
Chunk size and insertion/modification strides must be positive; invalid zero
values fail explicitly instead of reproducing the source's infinite loop or
division by zero. Arc retention for the collection and each chunk is part of the V benchmark's chunk-management
cost, so timings are not claimed to be directly identical to Rust's allocation
and reference-counting costs.
