# Performance results

This module translates every production function in the pinned performance implementation:
benchmark metadata and constants, iteration-rate calculation, owned output accumulation,
sorting, prefixed merges, category collapse, weighted comparisons, and Markdown reporting.
It also emits the serde-compatible JSON tuple/result/duration representation for run storage.
No profiling target or external command is executed by this file or its tests.

`Iterations` validates the nonzero invariant. Durations retain separate seconds and
nanoseconds; throughput deliberately truncates the denominator to integral milliseconds,
while the displayed mean and standard deviation retain submillisecond precision. Missing
success metadata/iteration counts preserve the source's panic invariant.

The pinned implementation's actual comparator and comparison formula are preserved even
where its prose disagrees: metadata-free rows sort first, importance/weight sort ascending,
metadata ties do not compare names, and shifts use baseline rate divided by new rate minus
one. Duplicate successful test names overwrite earlier values within their category. The
category adapter uses deterministic reverse-success traversal; Rust's hash-map iteration order is unspecified,
so the order of category rows is not a cross-language guarantee.

Names passed to reporting methods are borrowed and copied into retained results. Merging
and comparison consume their input outputs. Formatting borrows the original and explicitly
clones the sortable copy. `rows()` uses an apostrophe lifetime tied to the output owner.
Tests cover invariant rejection, integral-millisecond behavior, comparator edge cases,
Unicode prefixes, duplicate names, mismatches, zero weights, source sign thresholds,
formatting/newlines, JSON shape, and imported positive/negative ownership controls.
