# Foreground hang detection (rank 156)

The `hangdetector` module translates all 14 production functions and preserves
all 178 production comment lines from `crates/gpui/src/profiler/hang.rs`, lines
1–652, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.
The exact source blob and declaration/comment ledger are recorded in
`hangdetector_translation.json`. The trailing inline Rust tests are outside the
translation scope. This GPUI source and the V translation use Apache-2.0.

The implementation connects directly to the existing `gpuijournal` module.
It consumes a journal owner, retains its collector, seals newly collected entries,
records the first presentation, and returns owned incidents. Snapshots and event
metadata clone explicitly where Rust copied events containing static names.
Read-only calculations borrow their inputs. Instants and durations are unsigned
monotonic nanoseconds, matching the journal port's representation.

## Preserved logic

Activity accounting excludes passive pointer events, retains recent deliberate
input, tracks the 60-second active window, caps elapsed time, and excludes polls
interrupted by system suspend. Incident detection prioritizes single-event
thresholds, then measurable late frames, then blocking work when no frame work is
measurable. A discontinuous journal suppresses late-frame conclusions while
retaining threshold-qualified contributors. Contributors use stable descending
duration order, preserving source tie behavior.

Reporting trims idle time from the active window. Serialization retains the
measurement version, startup/steady phase, trigger, active-use flag, occupancy,
poll summaries, loss/discontinuity data, and contributor cap. The cap keeps the
longest contributors and emits them in start order. Nesting counts strict span
containment, so identical spans and the event itself add no depth. Durations
truncate to microseconds before conversion to milliseconds. The tagged JSON
serializer emits only the active contributor variant's fields.

## Typed dependency boundaries

`TimingHost` supplies the monotonic clock and the three missing sibling profiler
methods: `FrameTiming.work_start`, `FrameTiming.is_late`, and
`FrameTiming.dirty_to_draw_duration`. The clock has a real monotonic default;
the missing frame methods fail with explicit dependency-specific messages.
The native profiler can bind these callbacks without changing detector logic.
The focused tests provide deterministic timing callbacks so late-frame and draw
conversion decisions are executable. Journal collection, interval sealing,
occupancy, and shared ring ownership use the existing translated implementation.

The separate platform hang-monitor module re-exported by Rust is outside this
file's production logic and is not implemented here. No monitor thread or live
native UI sampling is claimed by this post-hoc detector.

## Validation

The focused checks cover active input and suspension, stable threshold ordering,
late-frame overlap and discontinuity, blocking-work fallback, contributor caps,
nesting and occupancy, tagged JSON, zero windows, defensive small-poll conversion,
and polling the real translated journal without replaying entries. The batch
validation record reports the actual compiler and completed native/sanitizer
gates; no patched or historical V compiler is used.

Full production shared-library compilation and all six behavior groups pass
with unmodified V `0.5.2 94e0969` (`94e0969dbedad6922644123ceaf18ee55919e719`)
and `-ownership -W -gc none`. The same six groups pass AddressSanitizer and
UndefinedBehaviorSanitizer; leak detection is disabled.
