# Timestamp formatting

Rank 358 translates all 29 production functions from the pinned Zed
`crates/time_format/src/time_format.rs`, including platform branches. The 43
production comments have an indexed provenance ledger in `source_comments.v`.

`Timestamp` is a copyable UTC instant plus an explicit display offset. Calendar
days, leap dates, duration truncation, locale tables, month differences, compound
year/month strings, and native epoch conversions retain the source behavior.
Linux's medium-timestamp fallback still includes the time, and the Windows date
failure fallback still says `Today`; these are source behaviors, not normalized
formatting choices.

`Formatter` owns its locale and native backend; formatting receivers borrow it,
and returned strings transfer ownership. Create one `Formatter` per application
or worker and retain it to match Rust's cached locale/thread-local formatters.
`system_formatter()` captures locale from LC_ALL, LC_TIME, then LANG; the caller
controls this cache lifetime explicitly. An absent locale falls back to en-US.

`NativeDateFormatter` is the typed placeholder for missing CoreFoundation and
WinRT bindings. Inject a native backend for production platform localization.
The default backend returns an explicit unavailable error. Windows takes the
source's fallback on failure; macOS fails explicitly, because the Rust branch
assumes that CoreFoundation returns a valid formatter/string. The adapter owns
the platform formatter resources and must release created native strings before
returning owned V strings. No native service is reported as implemented.

Compile all declarations with `v -ownership -gc none -no-skip-unused -shared
timeformat`. Compile and execute `timeformat/formatting_test.v` directly with
`-ownership` to run seven focused behavior groups.
