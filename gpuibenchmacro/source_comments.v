module gpuibenchmacro

// Verbatim production source comments; Rust source lines are recorded in the map.
// The frame budget math lives in `BenchReport` so `bench_context` is the
// single source of truth; `default()` supplies the default frame rate.
// A `StdRng` parameter may appear anywhere; the others are, in order, the input
// (when `inputs` is given) and the benchmark context.
// Criterion calls the routine several times (warm-up, then each sample), so the
// context and the RNG are rebuilt on every call: each one measures the same seed.
// Each seed is its own benchmark, named after it, so a baseline recorded under
// `SEED=n` compares against the same tree next time.
// One report per benchmark: per-iteration metrics differ across
// inputs and seeds, so blending them would make the summary meaningless.
