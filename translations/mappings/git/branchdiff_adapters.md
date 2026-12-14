# Branch diff translation and native boundaries

This module translates all 49 production functions and all five production comment tokens from `crates/git_ui/src/branch_diff.rs`, rank 322, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The two functions explicitly enabled only for tests or `test-support` and the inline test module are excluded. The JSON map records every production declaration and its continuation or callback implementation.

## Local behavior

Deployment records the original telemetry event, obtains the intended active repository, retains the default-branch future, and waits before updating the workspace. Missing repositories produce an asynchronous notification task. A missing default branch deploys ProjectDiff; a present branch uses the display diff only when the setting is DefaultBranch. Item reuse checks the merge base, repository identity, and optional expected buffer-list identity independently. Activation and initial navigation preserve their original arguments and order.

The comparison picker derives its selection from the active merge diff. Its shared callback owns the captured project and repository and weakly captures the workspace. The toolbar picker either deploys a separate view when it uses the display diff or changes the existing list's merge base and notifies the view. A retained button callback reads the toolbar's current active item at click time, focuses it, and defers dispatch. It does not freeze the item selected when the button was rendered.

Review tasks retain the repository future and base string, await completion, then upgrade the weak workspace. Workspace expiry is successful completion without dispatch. Receiver/repository errors and native update errors follow the error notification path. Persistence loading happens when its task is polled, validates a merge base, upgrades the workspace, and constructs the view. Saving starts the database future on the first background poll and retains it through Pending. Missing workspace database IDs and non-merge bases suppress saving.

The complete Item surface delegates the imported DiffMultibuffer operations, including search/type projections, focus, navigation, save and reload, project iteration, split creation, and workspace attachment. Splits reuse the same buffer list; save-as preserves the source's unreachable failure. Toolbar rendering includes all controls, conditional dividers, counts, spacing, icon attributes, tooltips, the branch-selection menu, and both action callbacks.

## Required native implementations

`Runtime` deliberately has no default implementations. GPUI must provide entity allocation, editor/event subscription, window and application updates, detached task scheduling, action dispatch, modal/popover presentation, and error notification. The imported DiffMultibuffer, repository, git-store, editor, persistence, and send-review-button operations are typed methods. Native repository methods return owned future leases with separate default-branch, diff-text, and unit-result polling types. A successful default-branch result may be absent; a successful diff-text result is a string.

The native scheduler must own and initially poll a scheduled DeployTask or ReviewTask, arrange readiness wakeups for Pending, and release completed or canceled tasks. It must invoke DeferredAction on GPUI's deferred dispatch turn. DeserializeTask and SerializeTask are owned pollable task values for the corresponding native scheduler; construction does not approximate their asynchronous bodies with an immediate operation. Native future destruction must cancel or release its outstanding work according to the imported future's contract.

`Node` is a typed render tree for the unavailable GPUI painter. The native renderer must preserve child order and each declared style, tooltip, event listener, menu, and retained entity. `render_send_review_button` is required because the helper is defined in another Rust module; the local toolbar supplies its exact review count and focus handle and attaches the local click handler to its returned node.

`Runtime.diff_base` produces a native snapshot of the imported DiffMultibuffer base. The source-facing `diff_base` method wraps that snapshot in an owned `DiffBaseView` tied to the BranchDiff borrow. Its `value` accessor returns a checked lifetime borrow. This explicit snapshot boundary avoids exposing an unchecked pointer into a GPUI-owned allocation. Repository IDs, entity IDs, paths, navigation payloads, events and erased entity types remain typed data or owned native handles; the Any projection is represented by its known source alternatives.

## Ownership and captures

Native resources use real `sync.arc.Arc` owners and Weak references. NativeLease has an idempotent Drop that invokes the required release function. BranchHandle and ToolbarHandle use shared cells and exclusive guards matching GPUI's single UI-thread update discipline. The small unsafe projection is isolated in those checked guards; native integrations must not send these UI cells between threads. Guard and view escape fixtures exercise the actual public accessors.

| Capture | Owners retained | Weak targets |
| --- | --- | --- |
| DeployTask | workspace, project, repository, default-branch future | notification workspace |
| ReviewTask | repository-diff future and base string | workspace |
| DeserializeTask | project and database | workspace |
| SerializeTask | database, base and pending save future | none |
| ConfigureEditor | buffer list, moved into the registered addon | none |
| ForwardEditorEvents | native subscription is held by BranchDiff | enclosing BranchDiff identity |
| BranchSelection | Arc callback, project, optional repository | workspace and optional view |
| PickerMenu | project, optional repository, selected branch | workspace and view |
| ToolbarAction / ReviewListener | typed action payload | actual toolbar / view |
| Review tooltip | cloned focus owner | none |

Task completion clears retained native futures and captures; dropping a pending task releases them as cancellation. Custom destructors replace owning arrays as well as dropping their contained native resources, so backing storage is also freed. Indexed borrows avoid implicit owner clones in iteration. Explicit scoped drops cover native snapshots and temporary upgrades where the current compiler does not reliably emit cleanup for a merely read owned parameter.

## Verification

The focused suite exercises registration/configuration, event forwarding, asynchronous pending/success/error/cancellation branches, default-branch fallback and display-list reuse, comparison callbacks, weak workspace expiry, item delegates and type projections, split sharing, persistence failures, toolbar render conditions and metadata, changed active-item callbacks, and native lifetime accounting. The full lifecycle retains both render nodes and pending tasks and asserts exactly 15 native leases created and 15 released. Ownership fixtures require rejection of a moved BranchDiff, an escaped base borrow, and an escaped actual mutable guard accessor, with an imported positive ownership control.

The standard batch-six validator records the exact unmodified compiler revision, source and input fingerprints, complete declaration compilation flags, behavior execution, sanitizer results, and diagnostic lines. No compiler patches or disabled ownership paths are part of this module.
