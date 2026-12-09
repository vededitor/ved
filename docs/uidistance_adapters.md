# Relative date formatting (rank 878)

The complete production logic from `crates/ui/src/utils/format_distance.rs`
is translated in `uidistance/distance.v`. Every source threshold, approximation,
prefix option, and past/future suffix is retained, including the source's
integer division and its unusual one-minute/hour plurals at exact thresholds.

`NaiveDateTime` is the typed adapter for chrono civil dates: seconds use a
naive Unix epoch scale and nanoseconds retain subsecond precision. Local values
carry the UTC offset associated with that date; `to_naive` applies that offset.
Callers provide chrono-valid date values. V's local clock supplies the
`format_distance_from_now` adapter. Fractional signed durations truncate toward
zero before their sign is reversed, as in the source.

`DateTimeType` remains copyable. `FormatDistance implements Owned` preserves
Rust's consuming builder calls even though its fields are copyable scalars.
Display borrows the builder and returns an owned string. A negative fixture
checks that a builder cannot be reused after a consuming option call.

The source's `distance_in_seconds` doc comment describes the sign oppositely
to its implementation. The V logic follows the implementation; its adjacent
comment explains that distinction. Original production comment tokens are
retained in `source_comments.v` for source audit.
