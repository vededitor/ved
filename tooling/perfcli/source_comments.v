module perfcli

// Original profiler documentation and logic commentary, retained in source order.
//! Perf profiler for Zed tests. Outputs timings of tests marked with the `#[perf]`
//! attribute to stdout in Markdown. See the documentation of `util_macros::perf`
//! for usage details on the actual attribute.
//!
//! # Setup
//! Make sure `hyperfine` is installed and in the shell path.
//!
//! # Usage
//! Calling this tool rebuilds the targeted crate(s) with some cfg flags set for the
//! perf proc macro *and* enables optimisations (`release-fast` profile), so expect
//! it to take a little while.
//!
//! To test an individual crate, run:
//! ```sh
//! cargo perf-test -p $CRATE
//! ```
//!
//! To test everything (which will be **VERY SLOW**), run:
//! ```sh
//! cargo perf-test --workspace
//! ```
//!
//! Some command-line parameters are also recognised by this profiler. To filter
//! out all tests below a certain importance (e.g. `important`), run:
//! ```sh
//! cargo perf-test $WHATEVER -- --important
//! ```
//!
//! Similarly, to skip outputting progress to the command line, pass `-- --quiet`.
//! These flags can be combined.
//!
//! ## Comparing runs
//! Passing `--json=ident` will save per-crate run files in `.perf-runs`, e.g.
//! `cargo perf-test -p gpui -- --json=blah` will result in `.perf-runs/blah.gpui.json`
//! being created (unless no tests were run). These results can be automatically
//! compared. To do so, run `cargo perf-compare new-ident old-ident`.
//!
//! To save the markdown output to a file instead, run `cargo perf-compare --save=$FILE
//! new-ident old-ident`.
//!
//! NB: All files matching `.perf-runs/ident.*.json` will be considered when
//! doing this comparison, so ensure there aren't leftover files in your `.perf-runs`
//! directory that might match that!
//!
//! # Notes
//! This should probably not be called manually unless you're working on the profiler
//! itself; use the `cargo perf-test` alias (after building this crate) instead.
/// How many iterations to attempt the first time a test is run.
/// Multiplier for the iteration count when a test doesn't pass the noise cutoff.
/// Do we keep stderr empty while running the tests?
/// Report a failure into the output and skip an iteration.
/// How does this perf run return its output?
/// Print markdown to the terminal.
/// Save JSON to a file.
/// Logs the output of a run as per the `OutputKind`.
// We're going to be in tooling/perf/$whatever.
// Get the test binary's crate's name; a path like
// target/release-fast/deps/gpui-061ff76c9b7af5d7
// would be reduced to just "gpui".
/// Runs a given metadata-returning function from a test handler, parsing its
/// output into a `TestMdata`.
// For v0, we know the ident always comes first, then one field.
// This should never be zero!
// Iterations may be determined by us and thus left unspecified.
// In principle this should always be set, but just for the sake of
// stability allow the potentially-breaking change of not reporting the
// importance without erroring. Maybe we want to change this.
// Same with weight.
/// Compares the perf results of two profiles as per the arguments passed in.
// Use the blank outputs initially, so we can merge into these with prefixes.
// A little helper to avoid code duplication. Reads the `output` from
// a json file, then merges it into what we have so far.
/// Runs a test binary, filtering out tests which aren't marked for perf triage
/// and giving back the list of tests we care about.
///
/// The output of this is an iterator over `test_fn_name, test_mdata_name`.
// --format=json is nightly-only :(
// Parse the test harness output to look for tests we care about.
// This should split only in two; e.g.,
// "app::test::test_arena: test" => "app::test::test_arena:", "test"
// Final byte of t_name is ":", which we need to ignore.
// Exclude tests that aren't marked for perf triage based on suffix.
// Pulling itertools just for .dedup() would be quite a big dependency that's
// not used elsewhere, so do this on a vec instead.
// Tests should come in pairs with their mdata fn!
// Be resilient against changes to these constants.
/// Runs the specified test `count` times, returning the time taken if the test
/// succeeded.
// Don't let the child muck up our stdin/out/err.
// Discard the output beyond ensuring success.
/// Triage a test to determine the correct number of iterations that it should run.
/// Specifically, repeatedly runs the given test until its execution time exceeds
/// `thresh`, calling `step(iterations)` after every failed run to determine the new
/// iteration count. Returns `None` if the test errored or `step` returned `None`,
/// else `Some(iterations)`.
///
/// # Panics
/// This will panic if `step(usize)` is not monotonically increasing, or if the test
/// binary is invalid.
// It's possible that the first loop of a test might be an outlier (e.g. it's
// doing some caching), in which case we want to skip it.
/// Try to find the hyperfine binary the user has installed.
/// Profiles a given test with hyperfine, returning the mean and standard deviation
/// for its runtime. If the test errors, returns `None` instead.
// Warm up the cache and print markdown output to stdout, which we parse.
// Parse json instead...
// Can't use .last() since we have a trailing newline. Sigh.
// Grab the values out of the pretty-print.
// TODO: Parse json instead.
// Durations are given in milliseconds, so account for that.
// We get passed the test we need to run as the 1st argument after our own name.
// We're being asked to compare two results, not run the profiler.
// Minimum test importance we care about this run.
// Where to print the output of this run.
// Spawn and profile an instance of each perf-sensitive test, via hyperfine.
// Each test is a pair of (test, metadata-returning-fn), so grab both. We also
// know the list is sorted.
// Pretty-printable stripped name for the test.
// Get the metadata this test reports for us.
// Time test execution to see how many iterations we need to do in order
// to account for random noise. This is skipped for tests with fixed
// iteration counts.
// This should almost never happen, but maybe..?
// Don't profile failing tests.
// Now profile!
// If stdout and stderr are on the same terminal, move us after the
// output from above.
// No need making an empty json file on every empty test bin.
