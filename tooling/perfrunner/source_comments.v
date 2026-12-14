module perfrunner

// Verbatim pinned-source comment inventory. Logic comments also accompany translated code.

// Rust line 1
//! The implementation of the this crate is kept in a separate module

// Rust line 2
//! so that it is easy to publish this crate as part of GPUI's dependencies

// Rust line 9
//! Preset identifiers and constants so that the profiler and proc macro agree

// Rust line 10
//! on their communication protocol.

// Rust line 12
/// The suffix on the actual test function.

// Rust line 14
/// The suffix on an extra function which prints metadata about a test to stdout.

// Rust line 16
/// The env var in which we pass the iteration count to our tests.

// Rust line 18
/// The prefix printed on all benchmark test metadata lines, to distinguish it from

// Rust line 19
/// possible output by the test harness itself.

// Rust line 21
/// The version number for the data returned from the test metadata function.

// Rust line 22
/// Increment on non-backwards-compatible changes.

// Rust line 24
/// The default weight, if none is specified.

// Rust line 26
/// How long a test must have run to be assumed to be reliable-ish.

// Rust line 29
/// Identifier for the iteration count of a test metadata.

// Rust line 31
/// Identifier for the weight of a test metadata.

// Rust line 33
/// Identifier for importance in test metadata.

// Rust line 35
/// Identifier for the test metadata version.

// Rust line 38
/// Where to save json run information.

// Rust line 42
/// How relevant a benchmark is.

// Rust line 45
/// Regressions shouldn't be accepted without good reason.

// Rust line 47
/// Regressions should be paid extra attention.

// Rust line 49
/// No extra attention should be paid to regressions, but they might still

// Rust line 50
/// be indicative of something happening.

// Rust line 53
/// Unclear if regressions are likely to be meaningful, but still worth keeping

// Rust line 54
/// an eye on. Lowest level that's checked by default by the profiler.

// Rust line 56
/// Regressions are likely to be spurious or don't affect core functionality.

// Rust line 57
/// Only relevant if a lot of them happen, or as supplemental evidence for a

// Rust line 58
/// higher-importance benchmark regressing. Not checked by default.

// Rust line 74
/// Why or when did this test fail?

// Rust line 77
/// Failed while triaging it to determine the iteration count.

// Rust line 79
/// Failed while profiling it.

// Rust line 81
/// Failed due to an incompatible version for the test.

// Rust line 83
/// Could not parse metadata for a test.

// Rust line 85
/// Skipped due to filters applied on the perf run.

// Rust line 101
/// Information about a given perf test.

// Rust line 104
/// A version number for when the test was generated. If this is greater

// Rust line 105
/// than the version this test handler expects, one of the following will

// Rust line 106
/// happen in an unspecified manner:

// Rust line 107
/// - The test is skipped silently.

// Rust line 108
/// - The handler exits with an error message indicating the version mismatch

// Rust line 109
///   or inability to parse the metadata.

// Rust line 110
///

// Rust line 111
/// INVARIANT: If `version` <= `MDATA_VER`, this tool *must* be able to

// Rust line 112
/// correctly parse the output of this test.

// Rust line 114
/// How many iterations to pass this test if this is preset, or how many

// Rust line 115
/// iterations a test ended up running afterwards if determined at runtime.

// Rust line 117
/// The importance of this particular test. See the docs on `Importance` for

// Rust line 118
/// details.

// Rust line 120
/// The weight of this particular test within its importance category. Used

// Rust line 121
/// when comparing across runs.

// Rust line 125
/// The actual timings of a test, as measured by Hyperfine.

// Rust line 128
/// Mean runtime for `self.iter_total` runs of this test.

// Rust line 130
/// Standard deviation for the above.

// Rust line 135
/// How many iterations does this test seem to do per second?

// Rust line 146
/// Aggregate results, meant to be used for a given importance category. Each

// Rust line 147
/// test name corresponds to its benchmark results, iteration count, and weight.

// Rust line 150
/// Aggregate output of all tests run by this handler.

// Rust line 153
/// A list of test outputs. Format is `(test_name, mdata, timings)`.

// Rust line 154
/// The latter being `Ok(_)` indicates the test succeeded.

// Rust line 155
///

// Rust line 156
/// INVARIANT: If the test succeeded, the second field is `Some(mdata)` and

// Rust line 157
/// `mdata.iterations` is `Some(_)`.

// Rust line 162
/// Instantiates an empty "output". Useful for merging.

// Rust line 168
/// Reports a success and adds it to this run's `Output`.

// Rust line 181
/// Reports a failure and adds it to this run's `Output`. If this test was tried

// Rust line 182
/// with some number of iterations (i.e. this was not a version mismatch or skipped

// Rust line 183
/// test), it should be reported also.

// Rust line 184
///

// Rust line 185
/// Using the `fail!()` macro is usually more convenient.

// Rust line 200
/// True if no tests executed this run.

// Rust line 206
/// Sorts the runs in the output in the order that we want them printed.

// Rust line 209
// Tests where we got no metadata go at the end.

// Rust line 212
// Then sort by importance, then weight.

// Rust line 221
// Lastly by name.

// Rust line 226
/// Merges the output of two runs, appending a prefix to the results of the new run.

// Rust line 227
/// To be used in conjunction with `Output::blank()`, or else only some tests will have

// Rust line 228
/// a prefix set.

// Rust line 246
/// Evaluates the performance of `self` against `baseline`. The latter is taken

// Rust line 247
/// as the comparison point, i.e. a positive resulting `PerfReport` means that

// Rust line 248
/// `self` performed better.

// Rust line 249
///

// Rust line 250
/// # Panics

// Rust line 251
/// `self` and `baseline` are assumed to have the iterations field on all

// Rust line 252
/// `TestMdata`s set to `Some(_)` if the `TestMdata` is present itself.

// Rust line 261
// Only compare categories where both           meow

// Rust line 262
// runs have data.                              /

// Rust line 267
// Running totals for averaging out tests.

// Rust line 270
// Yeah this is O(n^2), but realistically it'll hardly be a bottleneck.

// Rust line 272
// Only use the new weights if they conflict.

// Rust line 287
// There were no runs here!

// Rust line 292
// TODO: also aggregate standard deviation? That's harder to keep

// Rust line 293
// meaningful, though, since we dk which tests are correlated.

// Rust line 302
/// Collapses the `PerfReport` into a `HashMap` over `Importance`, with

// Rust line 303
/// each importance category having its tests contained.

// Rust line 326
// Don't print the header for an empty run.

// Rust line 331
// We want to print important tests at the top, then alphabetical.

// Rust line 334
// Markdown header for making a nice little table :>

// Rust line 343
// Happy path.

// Rust line 345
// If the test succeeded, then metadata.iterations is Some(_).

// Rust line 352
// Very small mean runtimes will give inaccurate

// Rust line 353
// results. Should probably also penalise weight.

// Rust line 367
// We have (some) metadata, but the test errored.

// Rust line 380
// No metadata, couldn't even parse the test output.

// Rust line 393
/// The difference in performance between two runs within a given importance

// Rust line 394
/// category.

// Rust line 396
/// The biggest improvement / least bad regression.

// Rust line 398
/// The weighted average change in test times.

// Rust line 400
/// The worst regression / smallest improvement.

// Rust line 404
/// Shim type for reporting all performance deltas across importance categories.

// Rust line 406
/// Inner (group, diff) pairing.

// Rust line 417
// We don't want to print too many newlines at the end, so handle newlines

// Rust line 418
// a little jankily like this.

// Rust line 439
// Pretty-print these instead of just using the float display impl.
