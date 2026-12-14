# Agent UI initialization translation

`agentuiinit` translates rank 258, `crates/agent_ui/src/agent_ui.rs`, at Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb`. The map covers all 23
source functions, including the nested selected-model converter, and all 89
production comment tokens in lines 1–1018. Comments remain next to actions and
logic, with an exact supplemental corpus. The module includes all 56 simple
action declarations, structured action payloads and source schema rules.

## Local implementation

Image resolution preserves the HTTP/HTTPS fast path, existing absolute paths,
and first existing path relative to the supplied worktree roots. All native
path operations are explicit imported boundaries.

Project file-link validation keeps the source's two-stage checks. A target
must have an open buffer or a file entry, and its worktree must still exist.
The original relative path is then walked component by component. Empty and
dot components are skipped. A parent component requires the current prefix
to name a directory, rejects canonical/symlink entries, and cannot pop an
empty prefix. Other components use the imported RelPath validity rule.
Absolute links use the matched worktree's UTF-8 root byte length and preserve
the source's separator trimming and byte-boundary rejection. Relative links
try stripping each visible worktree's root name before trying the original
path. Worktree and candidate iteration order remain unchanged.

`OpenPathTask` is the source's detached window task. It stores weak workspace
and project owners, tries an already validated project path first, and only
otherwise resolves an absolute file link through the imported project API.
An unresolved external link logs the source warning and never opens an empty
buffer. Context-update failures are ignored where the Rust code calls `ok`
or returns success; errors from the awaited resolve/open operations propagate
with the original context. Cursor movement requires a supplied point, an
editor item, and a singleton buffer. Native point conversion clips the external
coordinates, followed by navigation and centered autoscroll.

Agent IDs, legacy deserialization order and aliases, labels, icons, server
selection, initial-content ownership, profile customization, thread-source
labels, sidebar settings and token-count rounding are implemented locally.
The imported native ID is exactly `Zed Agent`, verified at pinned
`crates/agent/src/agent.rs:3235`. Serde's untagged compatibility parser tries
the legacy Agent shape before a plain AgentId string; custom agent objects
use the serialized `name` field. Native aliases are `NativeAgent` and
`TextThread`. `to_json` retains snake-case serialization. Stub-agent behavior
and test-support migration deferral are selected explicitly by the caller's
build mode; production callers pass false.

Startup preserves initialization and observer-registration order, skips model
settings during evaluation, installs skill-refresh and workspace callbacks,
updates command-palette visibility immediately and on later settings/flag
events, starts the production rules migration immediately, and records the
one-time layout-backfill marker. Test-support mode defers automatic migration
until flags are ready. New installations still receive the marker without
backfilling their layout. A read failure is logged and treated as an absent
marker, matching the source.

The skill hook visits all captured weak workspaces and refreshes existing
agent panels. Registry actions activate the first existing registry page after
refreshing it, or create a page when absent. Other workspace observers install
profile, cross-channel import and forced-migration actions. Captured filesystem
owners remain alive for the observer/action lifetime.

The forced migration task starts on its first poll, awaits the native
migration, logs its debug result and shows the source's autohiding toast only
when the weak workspace still upgrades. The toast's native notification type
is the source-local RulesToSkillsMigrationRerunToast type. Database writes are
concrete lazy tasks whose native executor must consume their final result and
log failures, as the source's write_and_log helper does.

Command-palette handling preserves all prediction-provider branches,
namespace changes and individual action lists. ManageSkills is always hidden.
Skill-creation actions are shown whenever AI is enabled, independently of the
agent-enabled setting. The disabled-AI branch does not modify multi_workspace.
Model selection preserves all five role updates, inline-alternative ordering,
and fallback detection from raw user settings. Only the four provider-changing
registry event categories refresh fallback and reapply settings.

## Native boundaries

Required interfaces have no default success implementation. The V code owns
all source-local branch, iteration, callback and task behavior.

| Interface | Imported operations |
| --- | --- |
| ImageHost | Native Path construction, absolute-path detection, existence checks and joining. Joining an absolute suffix must preserve the native replacement rule. |
| PathHost | SanitizedPath, PathStyle, UTF-8 conversion, Project/Worktree snapshots, open-buffer and entry lookup, RelPath construction/component validation and native path prefix stripping. Return snapshot collections in source order. |
| NavigationHost | Native workspace/project context updates; imported resolve/open futures; editor downcast and singleton-buffer access; external-coordinate conversion; editor navigation/autoscroll; logging and window task scheduling. |
| AgentServerHost | NativeAgentServer, CustomAgentServer and test-only StubAgentServer construction. The factory consumes the passed owners and returns an owner of the full native server. |
| SettingsHost | Global setting snapshots, native palette mutations, ordered model-registry operations and subscriptions. Selection methods borrow temporary model arrays; retaining them requires an independent clone. |
| MigrationHost | Imported migration and KVP futures, GPUI context access, toast realization, the native layout-backfill settings helper, task scheduling and logging. |
| WorkspaceHost | Workspace-store weak snapshots, panel access, native action registration, pane items, registry-page operations and the already translated/imported cross-channel thread-import entry point. |
| StartupHost | Imported module initialization, global skill hooks and observers, and rules-to-skills startup migration. InitModule identifies the concrete imported function; resource order is language-registry/filesystem for context-server setup and filesystem/prompt-builder for inline assistants. |

ImageSource, Path, RelativePath and ProjectPath are typed projections. Their
native owners preserve full foreign representations, including non-UTF-8
paths. `display` is for diagnostics and fixtures; native adapters must not
substitute it for filesystem identity. `path_utf8` returns no value for an
invalid UTF-8 native path. The RelPath methods must preserve the imported
normalization rules while validation receives the original relative spelling.

Optional owning native values use zero-or-one arrays. A native ready open
result must contain exactly one item; a resolve result contains zero or one
path. Pending futures install wakeups. Host schedulers own the concrete V tasks,
poll them on the source's executor, stop after a terminal result/error and drop
them on cancellation. GUI operations remain confined to the application
thread; atomic owners do not grant permission to invoke native objects from
other threads. The source's Rc server owners use the same thread restriction.

ActionSchema describes the imported Action/Serde/JsonSchema derive contract:
namespace, names, unit actions, denied unknown fields and optional fields with
None defaults. The native action adapter must register the generated action
set and apply these schemas; the structured V types do not implement a new
wire protocol. Permission request/session IDs retain their string form.

## Ownership and validation

Native entities use actual sync.arc strong/weak owners and required release
callbacks. Borrowed native views carry an apostrophe lifetime tied to the
owner. All task captures move into their scheduler. Workspace/project handles
in asynchronous navigation and migration captures are weak. Temporary weak
upgrades use explicit scoped drops. Paths, native poll results, observers,
actions and tasks have idempotent destruction where scoped cleanup is needed.
The unsafe blocks release owned containers; the port does not fabricate raw
native pointers or weaken ownership checking.

The source's error-context display is preserved through utilcore.ContextError,
which retains the native cause separately. This module uses utilcore.Json for
the small compatibility decoder and depends on the translated utilcore module.
Other application modules remain explicit required adapters.

Run the focused gate with the latest unmodified compiler:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch6.py --module agentuiinit
```

The gate audits exact function/comment coverage, compiles every production
declaration under -ownership -gc none -no-skip-unused, executes behavior groups
and checks the intended move/borrow rejection fixtures. Native fixture
adapters test local algorithms and ownership; connecting a live GPUI
application, project filesystem, language-model registry and database requires
the native interfaces above.

The final focused gate passed on unmodified V 0.5.2 at
`1bb7dc1e0159a18ec032dca0f11efe6f75504382`: 23 source functions,
89 comments, all production declarations, 16 behavior groups, two intended
ownership rejections and one positive fixture. Both test binaries passed
AddressSanitizer with `detect_leaks=0:halt_on_error=1` and no diagnostics.
Exact native counters cover external opening/cancellation, startup captures,
marker writes, forced migration, skill refresh and registry callbacks. Each
scope releases exactly the number of native owners it creates, and temporary
weak upgrades leave their external strong counts unchanged. Leak detection was
disabled for the V runtime; explicit counters cover the captured native owners.
