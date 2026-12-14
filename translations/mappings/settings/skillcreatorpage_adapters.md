# Skill creator page

This translates all 51 production functions and all 35 production comment
tokens in rank 234, `crates/settings_ui/src/pages/skill_creator.rs`, at Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb`. The production range is
lines 1–1231; following inline Rust tests are excluded. The source map includes
the complete rendering implementation and all 14 import/write helper functions.

## Page behavior

The constructor retains the native filesystem, HTTP client, focus handle,
editors, scroll handle, settings-window Weak reference and four subscriptions.
It preserves input placeholders, labels and tab order; the body buffer has the
source's wrapping, gutter/guide, modal-editing and line-highlight settings.
The name input receives initial focus. A detached Markdown continuation owns
the language lookup and weak editor reference, ignores lookup/update failures
and sets the language only when the editor remains alive and its buffer is a
singleton.

Only BufferEdited events trigger validation. URL edits also require focus,
preserving the source distinction between programmatic and user edits. Name
and description validation remain required imported agent_skills operations;
body validation, error clearing and notifications are local. Rust Unicode
White_Space trimming includes non-ASCII separators.

Form, URL and inline-install opening modes retain their separate behavior.
Inline installation parses supplied content without changing the URL input or
making a request. Deferred URL opening sets text before focusing the input,
then starts fetching when initial text was supplied. Imported fields are
applied in order, validated and followed by name-input focus. A 300 ms timer
debounces edits; explicit import cancels the old timer and fetch. Empty URLs
clear the status; unsupported URLs report their source error without fetching.

Save validates every field, prevents duplicate saves and resolves the selected
settings scope at click time. Matching project/worktree scope takes precedence;
otherwise a remote-global project or local directory is selected. A destroyed
settings window falls back to local. Pending saves block dismissal. Completion
clears saving/task state, invokes the optional skills-update hook and emits
Saved, or stores the error and notifies. The Save button calls save_skill
directly, preserving operation when focus lies outside the creator. Action
sequences invoke native boxed-clone for each action before dispatch.

## Rendering boundary

`Element`, `Layout` and `EditorAppearance` encode exact source builder arguments
and ordered children. The native GPUI renderer lowers these typed fields to
their corresponding builders; it does not supply page logic. Entity, focus,
scroll, theme syntax, font-feature and style references retain native owners.
IDs and visible labels remain strings because those are source string values.

V selects idle/fetching/error URL content, optional errors, switch state,
loading button text, error-versus-focus border priority, theme colors and
editor typography. GPUI spacing values retain source units; body minimum
height is 160 pixels and font size is 0.875 rem. Font weights preserve GPUI's
f32 values. The footer remains outside the scrolling form. `RenderHost` is
the narrower rendering subset of `PageHost`.

## Async ownership and native integration

`PageHost`, `ImportHost` and `WorktreeHost` are required typed placeholders for
imported GPUI, editor, app, HTTP, URL, filesystem, project and agent_skills APIs.
They have no default-success production implementations. Arc/Entity handles
use `wasmhostv080.Handle`; settings, detached Markdown callbacks and deferred
page updates use its actual Weak owner. The native-focus borrow has an
explicit apostrophe lifetime and cannot escape the page.

`DeferredAction.run` performs ordered editor/focus operations. `update_page`
upgrades its Weak page and dispatches the supplied mutation to the translated
`apply_mutation` in the native window/context. Subscription bridges call
`handle_editor_event`; they must not reimplement validation or import policy.
Dropping a subscription removes its callback. Deferred actions retain editor
owners independently of the page, as the source closures do.

`install_page_wake` installs a UI-executor registration holding only a Weak
page. `schedule_page_poll` queues the initial call to `poll_pending` after a
timer/import/save is installed. Native Job polls register later readiness
wakes with that registration. UI mutations run on the owning thread while
native network/filesystem work uses its proper executor. Detached Markdown
has its own scheduler. A destroyed page prevents later updates. Replacing or
dropping a pending task cancels its native future and releases moved captures.
Native jobs retain arguments used after return through completion/cancellation.

Explicit drops preserve source release points where the current compiler
otherwise omits cleanup for heap-promoted temporaries. Scope matching retains
the selected project identity before retiring unused project owners. Save
continuations keep fs, location and field captures until completion. Native
errors preserve their original owners through `api.Failure`.

## Import and worktree helpers

The imported URL parser preserves native WHATWG url::Url parsing and canonical
forms. Scheme/host checks, GitHub blob-to-raw conversion, Markdown extension
validation and error selection remain local. HTTP GET construction, sending,
bounded body reading and UTF-8 decoding are required native operations. The
source policy first fetches without credentials, then retries a 404 once when
a nonempty GITHUB_TOKEN was supplied. Authenticated requests disable redirects
and reject redirects returned by the HTTP client. Tokens are owned request
data and never substitute for native resource identities.

Successful bodies enforce the imported maximum file size. Frontmatter uses
the imported agent_skills parser; the local continuation trims its body and
preserves metadata. Plain Markdown derives a name from its source URL, defaults
to imported-skill, derives a description from its first useful line and applies
the imported description truncation. Error response excerpts preserve the
2048-byte bound without cutting through a UTF-8 codepoint.

Worktree writing owns native RelPath/PathBuf handles, including non-UTF-8 paths;
display strings appear only in source error messages. V builds relative paths,
asks the selected project about existing paths, rejects shared-project
creation/existing destinations, formats the skill file, creates a non-directory
entry and returns the native absolute path. Imported formatting and path
operations remain explicit contracts.

## Verification

The source audit checks exact source blob, every production function and every
original production comment. Full-declaration compilation uses unmodified
latest V with `-ownership -no-skip-unused -gc none`. Core, rendering and helper
tests cover behavior, failures, ownership/cancellation and native allocation
balances. Positive ownership fixtures exercise retained native owners and
borrowed focus; negatives check moves and escaped native borrows. Live GPUI,
network and project integration requires the native implementations above;
these modules do not constitute a complete editor port.
