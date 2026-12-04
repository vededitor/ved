// SPDX-License-Identifier: Apache-2.0
module hangdetector

// Pinned production comment ledger, alongside adapted implementation comments.
// Rust L1: ! Post-hoc detection of foreground hangs from the journal's event stream.
// Rust L2: !
// Rust L3: ! A hang is any single piece of foreground work — a task poll, an action
// Rust L4: ! handler, an input dispatch, a window draw, or platform presentation — that
// Rust L5: ! blocked the foreground thread for at least a threshold duration. An
// Rust L6: ! interval whose total foreground spend reached the frame budget also
// Rust L7: ! counts, even when no single event crossed the threshold: many small
// Rust L8: ! pieces of work can drop a frame — or starve a headless app — as
// Rust L9: ! thoroughly as one long stall. [`HangDetector`] drains the journal and
// Rust L10: ! reports each completed activity interval containing hangs as a
// Rust L11: ! [`HangIncident`].
// Rust L25: / Version of the power/visibility-aware measurement rules.
// Rust L34: / Detects foreground hangs by polling the journal.
// Rust L35: /
// Rust L36: / Detection is post-hoc: a hang is reported once an explicit presentation,
// Rust L37: / completed frame skip, or foreground-idle boundary completes its interval.
// Rust L38: / Work that never yields back to the foreground is not observed until it does.
// Rust L48: / The user counts as actively using the app for this long after deliberate
// Rust L49: / input.
// Rust L52: / Input that doesn't show the user is using the app: platforms deliver
// Rust L53: / pointer movement to background windows the pointer merely passes over.
// Rust L56: / Accumulates the time the user was actively using the app: within
// Rust L57: / [`ACTIVE_USE_WINDOW`] of deliberate input, excluding stretches interrupted
// Rust L58: / by a system suspend.
// Rust L61: / End times of recent deliberate input, oldest first, for
// Rust L62: / [`Self::was_active_during`].
// Rust L91: / Whether the user was actively using the app at some point from
// Rust L92: / `start` to `end`: deliberate input during that span or within
// Rust L93: / [`ACTIVE_USE_WINDOW`] before it.
// Rust L102:  Incidents are judged soon after they end; inputs older than this
// Rust L103:  can't be within the active window of anything still being sealed.
// Rust L132: / One sealed interval that contained at least one hang.
// Rust L135: / The interval the hangs occurred in, including all non-hang foreground
// Rust L136: / work recorded alongside them.
// Rust L138: / Which detection rule qualified the interval.
// Rust L140: / The events that caused the incident, longest first: those at least as
// Rust L141: / long as the threshold or the frame budget for [`HangTrigger::Threshold`]
// Rust L142: / and [`HangTrigger::BlockingWork`], and those overlapping the late frame's
// Rust L143: / work for [`HangTrigger::LateFrame`].
// Rust L145: / Whether the user was actively using the app during the incident (see
// Rust L146: / [`HangDetector::take_active_time`]), so rates per active hour can count
// Rust L147: / only incidents that happened during it.
// Rust L151: / The detection rule that qualified an interval as a [`HangIncident`].
// Rust L152: /
// Rust L153: / Recorded explicitly so consumers can separate the two classes without
// Rust L154: / re-deriving them from `stall_ms`, which stops working whenever the
// Rust L155: / detector's thresholds change.
// Rust L159: / A single event blocked the foreground for at least the hang threshold.
// Rust L161: / The interval presented a frame whose work exceeded its budget (see
// Rust L162: / [`FrameTiming::is_late`](crate::profiler::FrameTiming::is_late)).
// Rust L164: / The interval presented no frame whose work could be measured, but a
// Rust L165: / single event blocked the foreground for at least the frame budget,
// Rust L166: / long enough to delay a frame.
// Rust L171: / Every trigger.
// Rust L174: / The trigger's serialized name, e.g. `"late_frame"`.
// Rust L185: / Creates a detector reporting single events at or above `threshold`,
// Rust L186: / late frames, and blocking work of at least `frame_budget` (see
// Rust L187: / [`HangIncident::detect`]).
// Rust L188: / Only events recorded from this point on are observed.
// Rust L200: / The time since the previous call that the user was actively using
// Rust L201: / the app, as of the journal entries polled so far: within
// Rust L202: / [`ACTIVE_USE_WINDOW`] of deliberate input, such as key presses, clicks,
// Rust L203: / and scrolling, excluding polls that observed a system
// Rust L204: / suspend. Capped at `max_elapsed`, so time this thread spent suspended
// Rust L205: / isn't counted.
// Rust L210: / When the first newly drawn frame observed by this detector finished
// Rust L211: / platform submission. `None` until a presentation boundary is observed.
// Rust L216: / Drains newly recorded events and returns the incidents sealed since
// Rust L217: / the previous poll.
// Rust L245: / A [`HangIncident`] in a telemetry-friendly form: timestamps and durations
// Rust L246: / in fractional milliseconds since app startup (microsecond precision),
// Rust L247: / locations as plain data, contributor count capped by the converter.
// Rust L250: / Identifies the rules used to exclude interrupted measurements.
// Rust L252: / `"startup"` when the active window began before the first observed
// Rust L253: / newly drawn frame finished platform submission (see
// Rust L254: / [`HangDetector::first_present_at`]), otherwise `"steady"`.
// Rust L256: / `"threshold"`, `"late_frame"`, or `"blocking_work"` (see
// Rust L257: / [`HangTrigger`]).
// Rust L259: / See [`HangIncident::during_active_use`].
// Rust L261: / When the incident's active window started, in milliseconds since app
// Rust L262: / startup: the sealing frame's first invalidation, or the earliest
// Rust L263: / contributor's start when nothing was pending a repaint. Foreground
// Rust L264: / idle time between the previous frame and the cause is excluded.
// Rust L266: / Length of the active window in milliseconds: from the cause to the
// Rust L267: / seal. Exceeds `stall_ms` when several stalls piled up on one frame.
// Rust L269: / The longest single block of foreground work, in milliseconds: the
// Rust L270: / best estimate of the freeze a user perceived. Below the hang
// Rust L271: / threshold (possibly zero) when the frame budget alone triggered the
// Rust L272: / incident.
// Rust L274: / For presentation-sealed incidents, how long the submitted frame had
// Rust L275: / been dirty, in milliseconds.
// Rust L277: / What closed the incident: `"present"`, `"frame_skipped"`, `"idle"`, or
// Rust L278: / `"power_transition"`. This labels the boundary, not the hang's cause —
// Rust L279: / the cause is the first contributor.
// Rust L281: / Fraction of the active window the foreground spent working,
// Rust L282: / `0.0..=1.0`. Low values with a high `dirty_to_present_ms` indicate
// Rust L283: / throttling or scheduling delay rather than application work.
// Rust L285: / Total events recorded in the interval (before the contributor cap).
// Rust L287: / Count of task polls below the journal's floor.
// Rust L289: / Total duration of task polls below the journal's floor, in milliseconds.
// Rust L291: / Events lost to caps or ring overwrites.
// Rust L293: / Whether one or more journal entries were unavailable in the interval.
// Rust L294: / Threshold-qualified contributors remain valid, but cumulative budget
// Rust L295: / conclusions and boundary attribution are not trusted across the gap.
// Rust L297: / The incident's contributors (see [`HangIncident::contributors`]) in
// Rust L298: / start order. The cap keeps the longest ones; `stall_ms` is always
// Rust L299: / among them.
// Rust L301: / Contributors elided by the cap.
// Rust L305: / One hang contributor in serialized form.
// Rust L306: /
// Rust L307: / Foreground work nests: an input dispatch can synchronously draw a window,
// Rust L308: / a draw can poll a task. `depth` expresses that containment — a depth-1
// Rust L309: / event's time is already inside some depth-0 event's duration, so summing
// Rust L310: / sibling durations across depths double-counts.
// Rust L314: / A foreground task poll.
// Rust L316: / Where the task was spawned.
// Rust L318: / When the poll started, in milliseconds since app startup.
// Rust L320: / How long the poll blocked the foreground, in milliseconds.
// Rust L322: / How many other events in the interval contain this one.
// Rust L325: / An action handler.
// Rust L327: / The action's name.
// Rust L329: / When the handler started, in milliseconds since app startup.
// Rust L331: / How long the handler ran, in milliseconds.
// Rust L333: / How many other events in the interval contain this one.
// Rust L336: / A platform input dispatch.
// Rust L338: / The platform input variant dispatched, e.g. `"key_down"`.
// Rust L339: / Named `input_kind` because `kind` is this enum's serde tag.
// Rust L341: / When the dispatch started, in milliseconds since app startup.
// Rust L343: / How long the dispatch ran, in milliseconds.
// Rust L345: / Whether handling the input invalidated a window.
// Rust L347: / How many other events in the interval contain this one.
// Rust L350: / A window draw.
// Rust L352: / The window that was drawn.
// Rust L354: / When the draw started, in milliseconds since app startup.
// Rust L356: / How long the draw took, in milliseconds.
// Rust L358: / Time from the frame's first invalidation to the end of its draw,
// Rust L359: / in milliseconds.
// Rust L361: / Invalidations coalesced into the frame.
// Rust L363: / Time spent rendering views and requesting layout, in milliseconds.
// Rust L365: / Time spent computing layout and prepainting, in milliseconds.
// Rust L367: / Time spent painting, in milliseconds.
// Rust L369: / How many other events in the interval contain this one.
// Rust L372: / One phase of drawing a view whose own work took at least
// Rust L373: / [`crate::profiler::VIEW_TIMING_FLOOR`].
// Rust L375: / The view's type name.
// Rust L377: / The draw phase: `"request_layout"`, `"prepaint"`, or `"paint"`.
// Rust L379: / When the phase started, in milliseconds since app startup.
// Rust L381: / How long the phase took, including nested views, in milliseconds.
// Rust L383: / How long the phase took excluding nested views, in milliseconds.
// Rust L385: / How many other events in the interval contain this one.
// Rust L388: / Work spent submitting a frame to the platform.
// Rust L390: / The window whose frame was submitted.
// Rust L392: / When submission began, in milliseconds since app startup.
// Rust L394: / How long platform submission took, in milliseconds.
// Rust L396: / How many other events in the interval contain this one.
// Rust L401: / Milliseconds with microsecond precision: keeps `dbg!`/JSON output short
// Rust L402: / (`115.954` rather than `115.95400000000001` or `115954`).
// Rust L408: / Converts an incident, keeping at most `max_contributors` contributors.
// Rust L409: / `first_present_at` is the end of the first observed newly drawn frame's
// Rust L410: / platform submission (typically [`HangDetector::first_present_at`]);
// Rust L411: / incidents whose active window begins before it are tagged `"startup"`.
// Rust L488: / How many events in `events` strictly contain `event`'s span. Events with
// Rust L489: / identical spans don't count as containing each other, so `event`'s own
// Rust L490: / presence in `events` contributes nothing.
// Rust L553:  The sealer folds these out of snapshot events; a contributor
// Rust L554:  can therefore never be one, but serialize defensively as an
// Rust L555:  unnamed poll spanning the flush rather than panicking.
// Rust L572: / The incident's reporting window: from its earliest cause — the
// Rust L573: / sealing frame's first invalidation, or the earliest contributor's
// Rust L574: / start when no repaint was pending — to the seal. This trims
// Rust L575: / foreground-idle time between the previous frame and the cause, and
// Rust L576: / may begin before the underlying snapshot when a contributor was
// Rust L577: / already running at the previous seal.
// Rust L594: / Returns an incident when the snapshot contains an event that blocked
// Rust L595: / the foreground for `threshold` or longer; otherwise when the interval
// Rust L596: / presented a late frame, unless the journal lost events; otherwise, when
// Rust L597: / no presented frame's work could be measured, when an event blocked the
// Rust L598: / foreground for `frame_budget` or longer. See [`HangTrigger`].
