# Context menu translation: ownership and host adapters

This module translates the production portion of Zed's `crates/ui/src/components/context_menu.rs` at commit `1ee5d079e0c70319134f3579db345be210b808bb`: lines 1–2546, 93 functions, 67 comments and 14 macro invocations. The inline Rust tests at lines 2547–3742 are excluded under the repository's ranking convention. There is no production suffix or omitted source-local test-support code. The source and translation retain the crate's GPL-3.0-or-later license.

The function map is `context_menu_translation_map.json`; the exact comment ledger is `contextmenu/source_comments.v`. Ordinary V functions use explicit receiver parameters: `menu_confirm(mut menu, mut host)` corresponds to Rust's mutable receiver, while `render_menu_item(menu, ...)` borrows its inputs. Builders consume their input and return the resulting owner.

## Executed local behavior

The translated implementation performs menu construction, selection and wraparound, disabled/custom-item selection rules, primary and secondary confirmation, end-slot handlers, persistent rebuilds, nested submenu ownership, focus changes, blur suppression, hover tracking, geometry updates, accessibility state, delayed action dispatch, all rendering decisions, and every source-local listener/task closure. The renderer returns an owned tree of typed `Element` nodes. The GPUI host supplies final layout and painting; it does not interpret the menu's local state machine.

An open submenu retains its entity and dismissal subscription. Its `main_menu` back-reference is weak. Persistent rebuilds match a submenu's explicit ID, preserve that entity/subscription, remap its trigger bounds and selected index, replace its builder and rebuild its contents. Removed or disabled replacements close the submenu, choose the nearest selectable row and restore parent focus. A newly empty child schedules a deferred recheck before navigating to its parent.

Scalar `Option`s preserve source absence semantics. Owning optional values use zero-or-one arrays. The custom-icon path and SVG fields have explicit presence bits, so a present empty string remains distinct from absence. Element IDs are host-stable string encodings; `has_id` similarly distinguishes an explicitly empty ID from no ID. Icons are symbolic names; source `IconName` values are represented by their canonical names.

## Host contract

`Host` is the boundary for missing GPUI, keymap and application services. Its default native operations return explicit missing-adapter errors. Production callers supply these functions:

| Adapter | Input and responsibility |
| --- | --- |
| `create` | Produces a retained native handle of the requested kind, with a final-release callback. |
| `subscribe` | Consumes a `SubscriptionRequest`, retaining its weak menu target for the lifetime of the returned native subscription. Register `blur`, `focus_in`, or child `dismiss` delivery as specified. `inert_blur` intentionally installs a no-op listener, matching the source submenu constructor. |
| `effect` | Consumes an effect: refresh, notify, dismiss, focus, dispatch an owned action, or propagate an unmatched/already-clicked action. |
| `Action.partial_eq` | Compares the concrete action values for boxed-action matching. The default compares canonical name/payload values; a native dynamic-action bridge can supply its own equality implementation. |
| `binding` | Resolves an action's accelerator/ARIA shortcut in the optional action-focus context. The render path intentionally resolves both the ARIA text and visible accelerator, as the source does. |
| `contains_focus` | Answers whether a focus handle contains the focused handle. The default provides exact-handle equality for simple/headless hosts; a real GPUI bridge supplies descendant containment. |
| `Renderer.callback` | Borrows retained captures synchronously and returns an owned custom element. Used for custom rows, submenu triggers, and documentation asides. |
| `Handler.callback` | Borrows retained captures and executes an external handler. The source's public two-argument callback wrappers ignore action context; only the local action-dispatch wrapper focuses that context. |
| `Builder.callback` | Consumes a fresh `ContextMenu`, borrows the retained builder/capture record, and returns the built menu. Persistent and submenu builders are retained for rebuilds. |

`NativeHandle` owns an `Arc` around the host's native resource ID and release function. Cloning acquires another owner; the last owner calls release exactly once. Capture IDs are valid only while the enclosing capture owner is live. A host must not keep an unretained borrowed capture, focus/action pointer or element field beyond a synchronous callback.

The application feeds `deliver` with menu actions and native subscription events. A layout/painting adapter consumes the `Element` tree and invokes its registered `EventBinding`s through `dispatch_element_event`. Capture mouse-down/up handlers run before hover changes. Input-modality-independent hover retains its source meaning: typing while a pointer remains over a submenu trigger does not produce a pointer-leave event. The tree records roles, active descendants, checked state, focus tracking, tooltip action/context, hidden/hover-only slots, icon source/size/color, layout units, anchor corners, bounds, offsets and deferred priority.

Styles named `gap`, `padding`, margins and `max_width_rem` use rem units, matching the Tailwind-style source modifiers. Coordinates, sizes, explicit pixel widths, viewport heights, offsets and snap margins use pixels. `DefiniteLength` preserves pixel/rem/fraction variants. `Host.ui_font_size`, `ui_font_family` and `comfortable_line_height` must be populated from the native theme. The default host values are example inputs, not a replacement theme implementation. The wide-window threshold is viewport width divided by current rem size greater than 50 rem, corresponding to `rems_from_px(800)`.

`RegisterComponent` derives integration with the unported component registry, and `mod preview` references an external preview module. Neither contains a source-local runtime function in this ranked file. A native embedding registers `contextmenu` using its own component registry and renders the typed element tree; the standalone example exercises translated menu selection without that UI dependency.

## Ordering and executor rules

The host serializes menu events on its UI executor. `MenuRef` protects its state with a shared-state lock, while geometry captures have separate shared cells/maps. Synchronous host callbacks must not reenter the same menu while it is being updated. Native effects such as notify/dismiss enqueue delivery after the current update, matching GPUI's entity-update discipline. Parent/child operations and deferred callbacks preserve source ordering without detached V threads.

`Host.tasks` owns pending continuations. Call `run_due_tasks` when the UI loop advances; only tasks already queued at entry run in that turn. Newly enqueued work remains for the next turn. Action dispatch waits 50 ms, keyboard submenu opening suppresses blur for 150 ms, and cancellation back to a parent suppresses blur for 200 ms. Deadline comparison is strictly `now < deadline`; expiration clears the deadline. A dead weak target prevents both the task's menu update and delayed action dispatch.

Detached accessibility focus subscriptions remain in `Host.detached_subscriptions` until the host is released. Ordinary blur and submenu-dismiss subscriptions belong to the corresponding menu state. The returned element tree retains native focus/view handles and callback captures that its host needs. It retains weak menu references for updates, and independent strong geometry cells for later layout measurements. Custom row click handlers still execute after the menu itself expires; the subsequent weak menu update is skipped.

The source installs a submenu-specific `ListItem::on_click` inside `render_menu_entry`, then unconditionally installs its primary handler later in the same chain. Pinned `crates/ui/src/components/list/list_item.rs` (`860c78d1536f12a916373e2ec2684d3df37758e5`) assigns its single callback slot on each call, so the first callback is replaced. Its body remains translated as `replaced_submenu_entry_click`; only the final handler is bound. That sibling also suppresses click registration for disabled list items, which the typed dispatcher enforces. It confirms the three spacing variants `Dense`, `ExtraDense`, and `Sparse`.

Pinned GPUI geometry confirms half-open bounds containment (left/top included, right/bottom excluded), which `bounds_contains` implements. This matters at the edge of the submenu's 50-pixel padding zone.

## Scope of verification

The focused V suite exercises actual production paths through menu construction, native resource retention/release, selection, confirmation, persistent ID rebuild/remapping, deferred empty-child rechecks, accessibility/blur deadlines, 50-ms action dispatch and weak expiration, rendered disabled/checked/icon/accelerator/aside/end-slot choices, geometry measurement, pointer padding and click capture, and callbacks surviving menu destruction. A tenth group checks missing-adapter and failing-builder cleanup of partially acquired owners. Ownership fixtures test both consuming APIs and direct borrows. The native full-module gate compiles every function with `-no-skip-unused -shared`; the example alone is not a coverage claim.

AddressSanitizer checks invalid accesses/frees with leak detection disabled. Exact native acquisition/release and Arc-count assertions separately verify ownership cleanup. These checks do not claim that Zed's whole native UI, its platform renderer, or every value-only allocation is implemented or leak-audited.
