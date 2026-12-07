module zedreliability

// Source commentary retained verbatim at the corresponding translation boundary.
// Rust line 103
/// Periodically logs this process' memory usage, so that gradual memory growth can be
// Rust line 104
///
// Rust line 105
/// Logs on a fixed heartbeat, and additionally whenever resident memory changed
// Rust line 106
/// significantly since the last logged value, so that bursts of growth are timestamped
// Rust line 107
/// against the surrounding log entries.
// Rust line 336
// Sentry tag values are limited to 200 characters on a single line, so
// Rust line 337
// put a searchable prefix in the tag (which grouping rules also match
// Rust line 338
// on) and the full message in a context.
// Rust line 422
// TODO: feature-flag-context, and more of device-context like screen resolution, available ram, device model, etc
// Rust line 459
// NOTE: this is a bit of a hack. We want to be able to have internal
// Rust line 460
// metrics around build times, but we don't have an easy way to authenticate
// Rust line 461
// users - except - we know internal users use Zed.
// Rust line 462
// So, we have it upload the timings on their behalf, it'd be better to do
// Rust line 463
// this more directly in ./script/cargo-timing-info.js.
