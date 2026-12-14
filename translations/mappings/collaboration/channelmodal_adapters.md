# Channel modal translation

This module translates all 23 production functions and the action documentation
from `crates/collab_ui/src/collab_panel/channel_modal.rs`, rank 525 in `top800.txt`.
The source revision is `1ee5d079e0c70319134f3579db345be210b808bb`; the exact source
blob is `2c8f2d540d38979c6a8a5ece6e1de1c72fcfef12`. The source map is
`docs/channelmodal_translation.json`. This port retains the upstream
GPL-3.0-or-later license.

## Translated behavior

`ChannelModal` owns its stores, modal, picker and focus handles. Its delegate
implements the picker's initial empty search, manage/invite mode switching,
query reset, selected-index tracking,
the 100-member server search threshold, the complete-member local cache, fuzzy
matching, membership and pending-invite lookup, invitation confirmation, role
changes, member removal, sorted insertion and all context-menu role choices.
The existing `fuzzymatcher` module performs real matching. An empty local query
preserves member order; nonempty queries use the upstream descending score and
descending candidate-ID tie order. The sibling `ChannelMembership::sort_key`
contract is role, member/invitee kind and username in that order.

Member removal adjusts the existing matching indices and clamps selection.
Invitation inserts into the membership sort order without rewriting the old
manage-mode indices, as in Rust. Pending operations preserve their prompt titles,
server-error paths, focus effects and notification order. Menu creation, focus
and subscription run in the source order. A live context menu suppresses modal
dismissal; the menu dismissal handler releases the menu subscription, restores
picker focus and notifies the picker.

The owned render descriptions preserve the channel header, visibility checkbox,
public-link clipboard action, tabs, embedded uniform picker, heights, row avatar,
role and invitation labels, muted self label, ellipsis rules and the selected
row's deferred top-right menu overlay. The single `ToggleMode` action has its
source-qualified name and a typed dispatch operation.

## Ownership and external module boundaries

`NativeHandle` owns an actual reference-counted `NativeLease` with a required
final-release callback. Cloning increments the same `sync.arc` allocation and
the final owner releases the retained native resource. Handles are not numeric
identity substitutes: queued results, observers and dismissal callbacks use
real `arc.Weak` values and compare the Arc allocation before applying state.
Menu callbacks retain the picker strongly, while observer and completion
callbacks keep weak references. The `NativeHandle` destructor explicitly
releases its nested Arc.

Users have shared Arc ownership; local membership records and render values have
explicit owned or cloneable value semantics. `member_at_index` binds its returned
borrow to the delegate's apostrophe lifetime. Search tasks and operation tasks
own the stores, query strings and user values required across suspension.

Resource-owning task, completion, menu and render bodies use ordinary functions
behind their public method APIs. This preserves scope destruction with the
current unmodified compiler's method-cleanup lookup limitation. Temporary Arc
upgrades and menu construction owners have explicit consuming boundaries.
The constructed menu vector is explicitly cloned and its staging owner dropped
before return, avoiding the current checker's false moved-vector diagnosis.

The typed `Runtime` interface is the external boundary for GPUI entity creation,
observation, focus, subscriptions, notifications, clipboard, prompts and the
existing channel/user store requests. The native host must connect these methods
to the real application. It also schedules the owned search, visibility and
member-operation tasks on its executor. `set_mode` replaces queued searches;
the host must preserve GPUI Picker's task replacement/cancellation policy for
searches it has already scheduled. The source has no additional mode check when
applying a completed search, so this module does not introduce one. There is no
claim that a local adapter implements a GUI loop or the remote collaboration
service.

`MissingRuntime` makes all signatures compilable and reports absent native
operations explicitly. It never supplies successful network results or fabricated
native entities. Owned observer and dismissal arguments are explicitly disposed
of on its error paths.

## Validation scope

The nine behavior groups exercise modes and rendering; visibility, clipboard and
observation; server/cache boundaries and fuzzy tie order; invite/member/current
user decisions; role/removal updates and errors; sorted insertion and shared
users; every menu role and retained callback; row overlays; exact picker identity;
and native handle clone/drop behavior. Ownership fixtures reject reuse of a
consumed native handle and run a positive lifetime-bound borrow, explicit clone,
strong-count and weak-expiry control.

The batch validator compiles all declarations with the current unmodified V
ownership driver, runs the behavior groups normally and with ASAN/UBSAN, and
executes the positive control both ways. The machine-readable receipt records
the actual result and compiler identity; this document does not substitute for
that receipt.
