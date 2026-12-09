# Move-to-Applications boundaries

All 15 production functions from rank 940 are implemented; this source contains
no comments. The V port preserves opt-out checking, a shared atomic once-per-session
prompt, the three prompt choices, installation progress UI, replacement priority,
system-to-user fallback, exact rsync arguments, workspace filtering and quit-veto
handling. The render result retains the source's element nesting, theme roles,
spacing, text, sizes and three-second rotation.

`Host` names every native leaf: key-value storage, app/home paths, GPUI workspace
observation and prompt scheduling, dialogs/modals, filesystem/process operations,
window enumeration, quit preparation and restart. `MissingHost` makes unattached
operations explicit. Merely building or testing this module never installs an app,
runs rsync or restarts the editor; tests use a deterministic host.

The owned request moves into a prompt continuation. Workspace observation retains
an owned cloned request and `sync.arc.Atomic[bool]` for the session guard; atomic
swap prevents duplicate prompts across windows. Modal focus handles own an Arc-backed native resource. Modal construction consumes
one owner; the focus accessor clones shared ownership, and the last owner invokes
the native release callback. Paths passed to file operations
are borrowed; install results and restart paths are owned. Native hosts must
retain only their declared owned parameters, and must translate workspace IDs to
the original weak-entity behavior, including failure after a workspace closes.

Existing system installs are replaced first, then existing user installs. A failed
replacement returns immediately; fallback applies only when neither exists.
Failure messages retain contextual paths and the original system-copy error.
`CommandOutput.stderr` is the host's lossy UTF-8 conversion of native bytes.
Only multi-workspace windows are considered when preparing to quit.

Tests cover component-aware temporary locations, duplicate prompt suppression,
preference choices, replacement and fallback branches, failure display, canceled
restart and modal rendering/dismissal. Imported controls cover request cloning, shared focus-resource release and moved-request rejection.
