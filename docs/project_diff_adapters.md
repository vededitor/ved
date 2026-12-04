# ProjectDiff: source translation and native boundaries

This module translates rank **152**, `crates/git_ui/src/project_diff.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The selected file is 80,416 bytes and 2,362 lines. Production occupies lines 1–964, with two `cfg(test/test-support)` helpers at lines 361–369 omitted. The inline tests beginning at line 965 are excluded consistently with `top 200.txt`.

The [function map](project_diff_translation_map.json) records all **57 production bodies**. The [comment map](project_diff_comment_preservation.json) records all **12 production comment blocks, comprising 18 comment lines**, preserved beside their V counterparts. The [source inventory](project_diff_source_inventory.json) includes the original blob ID, source ranges, excluded functions and exact comment text.

## Behavior retained in V

- The seven workspace registrations preserve their action routing. The ordinary Diff action reads the configured base and deploys BranchDiff for the default-branch setting. DiffHead, Add and ViewUncommittedChanges use ProjectDiff; staged and unstaged actions retain their sibling routes.
- ToggleDiffBase passes `toggle_setting` to the settings-file updater. The updater must call it on the current file value while editing the file; a missing Git section or base is Head. It must not substitute a cached GitStore value.
- Deployment captures the intended repository before selecting an existing item. Existing items move to the beginning before activation; otherwise a new read/write HEAD diff is added. Repository IDs are compared through the Repository::id adapter, not through GPUI entity IDs, and an optional entry is selected only after any repository switch.
- Construction passes the exact empty-state message, DefaultDiffHunkRenderer selection, editable right editor, and weak GitPanelAddon workspace. Local selection-change events are re-emitted; all observations notify.
- Button state reduction includes all five secondary-hunk statuses. Overlapping hunks enable both staging and unstaging. Workspace/panel absence contributes false stage-all flags.
- Item behavior preserves forwarding, the fixed tab and telemetry labels, type projection, navigation, save/reload ownership, the unreachable Save As branch, split cloning and weak workspace failure.
- Serialization retains its no-op success and false event trigger. Deserialization creates the HEAD list on the window executor and then requires a live workspace.
- Toolbar rendering keeps the conditional diff statistics, grouped navigation, selected-range toggle versus separate stage/unstage actions, all-changes button selection, commit, optional review action, exact labels and tooltip action targets. Buttons retain their focus owners; their native renderer must use that focus for action tooltip lookup. Stage All and Unstage All route to GitPanel; other clicks focus the item and defer action dispatch.
- The database domain, WorkspaceDb dependency, both SQL migrations, upsert and select statements are concrete. The codec implements the pinned DiffBase serde representation: `"Head"`, `"Index"`, `"Staged"` and `{"Merge":{"base_ref":"..."}}`. Decoding also accepts serde's unit-object and struct-sequence forms, rejects duplicate variant/base_ref keys (including escaped keys), and ignores unknown Merge fields. Missing rows return Head and decoding/query errors retain source context.

## Ownership

`NativeHandle` owns a real `sync.arc.Arc[NativeResource]`; cloning increments its strong count. The last owner invokes the native release callback once. A `WeakHandle` is a real `arc.Weak`, and upgrading fails after the last strong owner disappears. A host registers its native ownership when creating a handle; repeated ownership of an already registered resource uses `clone()`.

Project, diff, editor, focus, subscription and navigation leases therefore have real lifetimes rather than integer-only placeholders. Workspace and toolbar item references are weak. The host must keep each subscription callback target weak to avoid a cycle; it invokes `on_diff_event` or `on_diff_observation` only after upgrading the target.

The original `&DiffBase` query crosses a missing native App boundary. `diff_base` obtains a coherent immutable snapshot and returns a `DiffBaseLease` that retains the native diff and owns the snapshot. Its `get['a]() &'a DiffBase` method returns a compiler-checked borrow. This avoids returning a reference to a temporary host response and observes the current native base rather than caching HEAD.

Read-only state and host parameters use V references. Ownership-bearing arguments move into their destination; independent reuse is explicit through clone. `DeserializeTask` and `SaveDiffBaseTask` own their moved captures until completed or dropped. Native pending save/reload tasks own their cancellation/completion resource. Render descriptions own their retained resources and text, so they can outlive the borrowed state used to construct them.

Zero-or-one arrays represent several Rust Option values. Native providers must return at most one repository/path, and the port checks that cardinality. An already-ready `Task<Option<Entity<ProjectDiff>>>` from clone_on_split is represented as an immediately constructed zero-or-one result.

## Native adapters

`Host` contains typed callback declarations and explicit error-returning defaults for the unavailable APIs. Constructing the module with `Host{}` compiles but cannot create a native diff; it reports the missing operation. Source-local policy is implemented in V and is not hidden in these defaults.

The native host supplies the following operations:

| Boundary | Required contract |
| --- | --- |
| DiffBufferList and DiffMultibuffer constructors | Consume CreateDiffSpec ownership, apply the supplied read/write, renderer and addon settings, and return an independently owned native handle. |
| GPUI entity and subscription creation | Return a real entity/subscription lease. Subscribe callbacks to the V handlers with weak target ownership. |
| Diff snapshot | Return the current hunk existence, selected ranges' secondary statuses, selection flag, changed line counts, review count, empty state, dirty and conflict flags. Selection filtering remains Editor/DiffMultibuffer's external operation. |
| Diff resources and state | Forward editor, multibuffer, focus, branch list, repository/base queries and mutation operations; returned handles are owned. |
| Workspace | Maintain the authoritative typed ProjectDiff items in WorkspaceState.items, in workspace iteration order; reflect closure/removal in that array. Activation, addition, sibling deployments and registrations are native operations. |
| Settings | Edit the current settings file with the supplied reducer, creating missing Git settings and defaulting the absent base to Head. |
| Toolbar | Resolve the upgraded toolbar identity to the matching borrowed ProjectDiff in WorkspaceState.items. Render the returned element/group descriptions, use button focus leases for tooltips, and invoke click_toolbar_button for click routing. |
| Deferred actions and tasks | Preserve event order. Run complete_deserialize on the window executor and complete_save_project_diff_base on the database writer. Forward native task completion/cancellation. |
| Persistence | Run migrations in declaration order and bind item ID, workspace ID and serialized base in the stated order. Select returns zero or one owned string. |
| Editor events and project items | Use the external Editor event conversion and DiffMultibuffer project-item enumeration. Retaining a borrowed owner requires cloning it. |

GPUI App/Window/Context parameters are represented by these host services and native leases. Native callbacks may report missing-integration errors through V result types; this is explicit additional error handling at the adapter boundary. Native rendering, editor operation execution, filesystem settings writes and database scheduling still require those adapters.

## Validation

Use the latest unmodified upstream V as required by AGENTS.md, with `-ownership`. The tests in `projectdiff/behavior_test.v` cover hunk status reduction, toolbar branches and tooltip ownership, real Arc/Weak counts and expiry, JSON variants and malformed payloads, database defaults/binding/error context, construction, current diff-base snapshots, deserialization after workspace destruction, and missing-adapter errors.

Suggested focused commands:

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v"
"$V_COMPILER" -ownership -W -gc none -enable-globals -cc gcc -nocache -no-parallel -no-skip-unused -shared -o /tmp/projectdiff.so projectdiff
"$V_COMPILER" -ownership -W -gc none -enable-globals -cc gcc -nocache -no-parallel test projectdiff
```

Compilation and test execution are coordinated by the batch GitHub Actions workflow. This document does not claim that a native Zed editor has been run, or that unexecuted checks passed. The batch validation record and workflow logs are the evidence for the actual compiler revision and results.
