# Theme selector translation

`themeselector` translates the rank-556 production selector, including sorted
and filtered theme lists, preview/revert/confirm, dynamic appearance selection,
fuzzy matching, selected-theme retention when filtering produces no results,
original-theme markers, footer actions, registration and modal entry points.

Themes, filesystem adapters and selector tokens have real Arc/Weak ownership.
`MatchTask` owns its query and candidate snapshot; running it consumes the task.
It uses the existing translated `fuzzymatcher` algorithm with the source's case,
length and 100-result settings. `apply_matches` implements the original UI task
completion logic. Native scheduling can move the task to a worker and return the
owning result without borrowing the selector across an asynchronous boundary.

`Runtime`, `FileSystem`, `SelectorView`, `MatchView`, and `Footer` are typed
boundaries for GPUI, the theme registry, settings files and telemetry. Confirming
queues an owning `SaveTask` with a real filesystem Arc clone, so dismissal cannot
invalidate an outstanding settings write. The native executor takes the task and
calls its supplied writer; `run_pending_saves` provides deterministic execution.
The default writer reports unavailability.
A live weak selector is required to emit dismissal. Preview updates only the
in-memory settings and retains the original opposite-appearance theme.
The upgraded selector transfers into an owning event helper so it is released
after notification; reference-count assertions cover both confirm and dismiss.

Action dispatch creates an owning `ModalRequest` with the cloned workspace
filesystem and action filter. The native workspace consumes that request after
ensuring an active workspace and uses `build_theme_selector` for the theme modal;
the icon-theme request is explicitly delegated to that separate module. The
selector retains uniform-list configuration. Footer records preserve the exact
layout and button metadata, with URL and extension actions crossing `FooterHost`.

`FileSystem.write` and `FileSystem.release` are native or host-managed callback
hooks keyed by the filesystem ID. The filesystem's `Drop` releases the native
resource. A host supplying captured V callbacks must keep their explicit closure
lifetime alive through all calls, including the final release, and dispose it
afterward; the filesystem does not own arbitrary captured-function allocations.
