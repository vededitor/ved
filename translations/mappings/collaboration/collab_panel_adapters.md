# Collaboration panel adapter contracts

Rank 55 translates the complete production scope of
[crates/collab_ui/src/collab_panel.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/collab_ui/src/collab_panel.rs)
into **collabpanel**. The inventory covers 118 production function bodies,
27 comments and 37 macro invocations. The inline **entries_as_strings**
test-support helper and its 11 formatting macros are excluded under
top50.txt. Exact hashes, source locations and supplemental evidence are in
collab_panel_upstream.json; adjacent function, macro and comment ledgers
record every source entry.

The module implements panel state, section/channel construction, navigation,
filtering decisions, selection identity, scroll anchoring, editing, favorites,
menus, render decisions, notification wording, task replacement and completion
order. Native rendering, fuzzy matching, persistence and collaboration services
are typed integration boundaries. An omitted adapter returns an explicit
error. Scheduling an operation does not establish that it succeeded.

## Host functions

| Function | Contract |
| --- | --- |
| effect(&Effect)! | Apply the named native UI/editor/store operation. The argument is borrowed; a retaining host must copy it. |
| schedule(Work)! | Consume the complete request and its captured owners. Start its native operation, or retain it until the scheduled turn, and deliver the actual result to its continuation. |
| observe(Watch, &WeakHandle, &NativeHandle)!NativeHandle | Create the specified observer/subscription; its returned strong resource unsubscribes on final release. |
| detach_observe(Watch, &WeakHandle, &NativeHandle)! | Attach an editor subscription to the native editor lifetime, independently retaining its weak target. |
| match_strings(&[]Candidate, &string)![]StringMatch | Supply Zed's fuzzy matcher with its scoring, highlight positions and ordering. Candidate IDs are bounded indices into this call's collection. Full-width remote user IDs are never narrowed. |
| read_kvp(&string)!Lookup | Read the native key-value store; found distinguishes absence from empty stored text. |
| create_menu(&MenuModel)!MenuResources | Construct the native menu and return menu, focus and dismissal-subscription owners. The panel also retains the callback model. |
| create_toast_focus()!NativeHandle | Construct a toast focus handle. |
| show_toast(Toast)! | Consume the entire toast, including actor, focus and weak workspace/panel captures, into the workspace notification. |
| channel_link(u64, bool)!string | Return a native channel URL, or notes URL when the Boolean is true. Notes use no anchor. |
| workspace_app_state(&NativeHandle)!NativeHandle | Clone the workspace's native shared AppState for project/channel joining. The returned owning lease belongs to the detached request. |

Each **NativeHandle** contains a real Arc of a typed resource, plus a routing
identifier. Cloning acquires another owner; final drop invokes the typed
release callback exactly once. **WeakHandle** contains a real Weak.
Identifiers alone retain no resource. The host associates those leases with
the corresponding native entities. Snapshot strings and arrays are independent
V values; snapshot owner fields retain the native objects whose Rust handles
were cloned. User, channel and peer IDs remain u64.

Opening channel notes transfers a strong workspace capture. Project/channel
joining retains the cloned AppState; the source's separate weak workspace
argument remains weak. Direct follow/open-screen workspace calls retain a
temporary workspace lease until the host invokes the native method.

## Work and completion

The scheduler owns **Work** and must not retain a borrowed pointer to the
caller's stack. Work carries its operation, arguments, strong captures, weak
captures, optional cancellation receiver and selected native screen source.
Its first two general weak captures are panel and workspace. The separate
room_weak field represents the screen-enumeration task's weak room.

**complete_work(mut panel, &work, &result)** applies source-local completion
logic to a live panel. It checks weak identity, cancellation and attached task
tokens. Replacing serialization, toast or mark-read task guards cancels the
old work. Completion marks a matching guard complete before removing it.
Mark-read tasks are removed even on request failure, matching the Rust order.

Detached operations continue independently of the panel. A host whose weak
panel expired uses **resume_detached(&work, &result, &host)**. It continues
approved remove-contact/channel prompts using captured stores and preserves
the detached error policy. A successful root creation or leave-channel prompt
needs the panel for its next source operation; if that panel expired, the
continuation emits the source's failed weak-update error. Live panels use
complete_work for those branches.

Prompt work carries exact text and ordered button labels separated by
newlines, with warning-level presentation. Only an actual answer index zero
issues the removal operation. These are code contracts; the fixtures do not
contact collaboration services or send messages/invitations.

**WorkResult.success** means the external operation finished successfully.
Error codes and direction tags select the visibility, nesting and CLA-specific
messages. Prompt errors, workspace notifications and logged errors are distinct
effects. Operations whose source tasks simply detach do not gain extra error
notifications.

### Deferred sharing and native sources

**deferred_share_project** captures the project before window.defer. At that
later event-loop turn the host calls
**execute_deferred_work(&work, &fresh_snapshot, &host)**. It resolves the
then-current active room and sharing state before issuing share/unshare work.

**deferred_screen_share** captures the room before the defer. Its fresh facts
must describe that captured room, even if the global active room changed.
The continuation reads screen-sharing and compositor state at the deferred
turn. The Wayland branch retains its room through invocation. The non-Wayland
branch downgrades the room for source enumeration, matching GPUI
Context::spawn's weak entity parameter.

Successful enumeration calls
**complete_capture_sources(&work, sources ScreenSources, &host)**, a consuming
boundary. It checks/upgrades the weak room, retains the first native source
in Work.sources, and releases every unused source before returning. An expired
room logs the failed update and drops the whole result. The subsequent native
sharing invocation uses the selected source and weak room target; an integer
ID cannot substitute for a live room.

## Render and callback models

**render_panel** returns an owning RenderModel for a visible range. It includes
action bindings, dispatch context, focus, rows, menus and retained menu
entities. The host realizes those models through GPUI. **invoke_action**,
**invoke_callback** and **invoke_toast_callback** dispatch typed production
behavior. CallbackEvent supplies the current click position, hover state and
borrowed dragged channel facts.

Rows preserve names, icons, tooltips, labels, highlights, availability,
pending state, facepile limit, disclosure, hover styles, drag rules,
indentation and selected/active state. Theme token names stand for native
colors/font inputs. The explicit height_unit is "rems": a row is 1.625 rems.
Tree canvas height converts using panel_row_height_pixels(rem_size).
The pinned UI baseline is 16 pixels, so a rem size of 20 yields 32.5 pixels.

Contact tooltips recompute current room presence when shown, using
**contact_tooltip** with the retained contact/calling facts. Channel tooltips
call **render_join_channel_tooltip** with fresh participants. Contact menu
callbacks retain the source contact even after it disappears from a newer
snapshot. Native context-menu closures retain a strong panel capture where
the source explicitly clones its entity; ordinary panel listeners are weak.

**focus_panel with Effect.value=true queues window.defer**. It must not focus
immediately. The toast emits its synchronous dismissal event after queuing
that focus. The set_active path similarly requests deferred toast dismissal.
The host retains the queued weak target until the deferred turn and ignores
it if expired.

Editor insertion uses insert_editor_text, letting the native editor apply it
at its actual selection/caret. The host forwards editor text/focus events and
fresh snapshots through filter_edited, name_editor_blurred,
channel_created_or_renamed and stores_changed.

## Persistence keys

The pinned production bootstrap creates session IDs using
Uuid::new_v4().to_string(), and Session/Workspace return that same string.
The native boundary therefore accepts canonical lowercase UUID session IDs,
or the higher-priority numeric database ID. **load** and **serialize** validate
that contract. Rust Session::new itself accepts a broader string domain;
this document does not claim its Rust type enforces UUIDs.

Within the validated domain, the quoted representation matches the source's
Debug-formatted key, for example **CollaborationPanel-"7"**. It is not changed
to an unquoted ID. A successfully parsed saved panel still notifies when its
collapsed list is empty or null. Presence of the occupied-filter key enables
the filter regardless of its stored text.

## Validation and compiler lowering

Use the ownership compiler recorded for this batch:

~~~sh
export V_COMPILER=/absolute/path/to/v_ownership
./scripts/test_collabpanel.sh
python3 scripts/check_collabpanel_ownership.py
python3 scripts/record_collab_panel_translation.py /path/to/pinned/collab_panel.rs
~~~

Behavior fixtures use populated native-owning users, contacts, channels,
rooms, menus, toasts, capture sources and queued work. Each scenario checks
all acquisitions against final native releases after queues are drained.
The compiler probes exercise real consuming APIs, require the intended
diagnostic location, and accept valid cloned/borrowed counterparts.

The pinned compiler has known cleanup/provenance limits. Owning collection
results use explicit wrappers. Ownership-sensitive implementations use
ordinary functions with thin Clone/Drop methods. Favorites build fuzzy
candidates using borrowed snapshot indices, avoiding a conditional temporary
owner collection whose cleanup was misplaced by the compiler. Unused consuming
error adapters bind an owning local so rejected work releases its leases.
There is no unsafe code, disabled ownership check, patched generated C, or
identifier-only substitute for a native owner.

The tests establish the exercised source-local behavior and ownership
boundaries. A native GUI/service integration must implement the host contract;
this module alone is not a complete running Zed application.
