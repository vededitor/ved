module picker

// Exact retained comment tokens from the pinned Rust production source.
// The line ledger in docs/picker_translation.json maps these comments to Rust;
// explanatory V comments also accompany the corresponding local algorithms.

// Rust source line 67
/// Confirms the selected completion in the picker.

// Rust source line 69
/// Toggles the preview between hidden and visible.

// Rust source line 71
/// Shows the preview to the right of the results.

// Rust source line 73
/// Shows the preview below the results.

// Rust source line 75
/// Hides the preview.

// Rust source line 77
/// Opens the footer's actions menu.

// Rust source line 79
/// Toggles multi-select mode, in which clicking items adds them to

// Rust source line 80
/// the selection instead of opening them

// Rust source line 82
/// Toggles the current item in the multi-selection and advances to

// Rust source line 83
/// the next item, starting multi-select mode if it isn't already

// Rust source line 84
/// active

// Rust source line 89
/// ConfirmInput is an alternative editor action which - instead of selecting active picker entry - treats pickers editor input literally,

// Rust source line 90
/// performing some kind of action on it.

// Rust source line 105
/// A self-contained modal: draws its own elevated background and dismisses

// Rust source line 106
/// when it loses focus. May optionally be resized (persisting its size);

// Rust source line 107
/// resizing only makes sense for modals.

// Rust source line 109
/// A popover attached to a menu/trigger: draws its own elevated background

// Rust source line 110
/// and dismisses when it loses focus, but is never resizable.

// Rust source line 112
/// Embedded inside a larger container (e.g. another modal) that provides its

// Rust source line 113
/// own chrome and handles dismissal.

// Rust source line 117
/// The default size for a given preview layout. With the preview hidden the

// Rust source line 118
/// picker uses its standard size; showing a preview expands it to the larger

// Rust source line 119
/// "telescope" size so the results pane isn't cramped beside the preview.

// Rust source line 136
/// The size the picker opens at (and resets to). Defaults depend on whether

// Rust source line 137
/// the picker has a preview; see [`Picker::initial_width`] / [`Picker::max_height`].

// Rust source line 140
/// An external control to display a scrollbar in the `Picker`.

// Rust source line 142
/// How the picker is presented, which controls its chrome and behavior.

// Rust source line 144
/// Bounds tracking for the picker container (for aside positioning)

// Rust source line 146
/// Bounds tracking for items (for aside positioning) - maps item index to bounds

// Rust source line 149
/// Handle for the default footer's Actions popover menu. Used to keep the

// Rust source line 150
/// picker open while that menu has focus.

// Rust source line 158
/// Render the editor at the start of the picker. Usually the top

// Rust source line 160
/// Render the editor at the end of the picker. Usually the bottom

// Rust source line 167
/// Name of the picker, this is the key for serialization. We could use the

// Rust source line 168
/// typename of the delegate but then a rename would break persistence.

// Rust source line 190
/// Called before the picker handles `SelectPrevious` or `SelectNext`. Return `Some(query)` to

// Rust source line 191
/// set a new query and prevent the default selection behavior.

// Rust source line 213
// Allows binding some optional effect to when the selection changes.

// Rust source line 233
// Delegates that support this method (e.g. the CommandPalette) can chose to block on any background

// Rust source line 234
// work for up to `duration` to try and get a result synchronously.

// Rust source line 235
// This avoids a flash of an empty command-palette on cmd-shift-p, and lets workspace::SendKeystrokes

// Rust source line 236
// mostly work when dismissing a palette.

// Rust source line 247
/// Override if you want to have <enter> update the query instead of confirming.

// Rust source line 256
/// Whether this delegate supports selecting multiple items at once. When

// Rust source line 257
/// `true`, the delegate owns the multi-selection state; the picker only

// Rust source line 258
/// drives the generic UX (toggle action, indicator, click routing).

// Rust source line 262
/// Whether the item at `ix` is part of the current multi-selection.

// Rust source line 266
/// Toggle whether the item at `ix` is part of the multi-selection. Items

// Rust source line 267
/// that cannot participate in multi-selection (e.g. non-file entries)

// Rust source line 268
/// should leave the selection unchanged.

// Rust source line 276
/// Number of items currently in the multi-selection.

// Rust source line 280
/// Clear the multi-selection.

// Rust source line 282
/// Open every item in the multi-selection. Called on confirm when the

// Rust source line 283
/// selection is non-empty; implementations should clear the selection.

// Rust source line 291
/// Instead of interacting with currently selected entry, treats editor input literally,

// Rust source line 292
/// performing some kind of action on it.

// Rust source line 312
/// Called when `SelectChild` fires (e.g. shift-right-arrow). Return `Some(query)`

// Rust source line 313
/// to step into the currently selected item (e.g. a directory); the picker

// Rust source line 314
/// will set the query and refresh matches.

// Rust source line 323
/// Called when `SelectParent` fires (e.g. shift-left-arrow). Return `Some(query)`

// Rust source line 324
/// to step back to the parent; the picker will set the query and refresh

// Rust source line 325
/// matches.

// Rust source line 338
/// Prevent closing the modal on clicking in a popover menu that portrudes out

// Rust source line 339
/// This is already set by the Actions menu from the picker, this is here to

// Rust source line 340
/// support extra menus added by the delegate.

// Rust source line 345
/// An optional control rendered at the trailing edge of the search bar, e.g.

// Rust source line 346
/// a filter toggle. Returning `Some` is the easy way to add such a control;

// Rust source line 347
/// for full control over the search bar, override [`Self::render_editor`].

// Rust source line 356
/// Overrides the search bar entirely. Most delegates should return `None`

// Rust source line 357
/// to get the picker-rendered default (which includes

// Rust source line 358
/// [`Self::searchbar_trailer`] and the multi-select toggle); override for

// Rust source line 359
/// full control over the search bar.

// Rust source line 373
/// Called on the delegate when opening a preview to the side. Delegates can

// Rust source line 374
/// then change how much space they use for rendering the match

// Rust source line 404
/// Overrides the picker's footer.

// Rust source line 405
///

// Rust source line 406
/// Note there normally isn't a footer unless this is set or the picker has

// Rust source line 407
/// a preview. If the picker has a preview add actions to it using picker_actions.

// Rust source line 416
/// Make this non-empty to have an `Actions` menu show up in the footer

// Rust source line 433
/// Returns the index of the item whose documentation aside should be shown.

// Rust source line 434
/// This is used to position the aside relative to that item.

// Rust source line 435
/// Typically this is the hovered item, not necessarily the selected item.

// Rust source line 457
/// A picker, which displays its matches using `gpui::uniform_list`, all matches should have the same height.

// Rust source line 458
/// The picker allows the user to perform search items by text.

// Rust source line 459
/// If `PickerDelegate::render_match` can return items with different heights, use `Picker::list`.

// Rust source line 471
/// A picker similar to [`uniform_list()`](Self::uniform_list) however this picker has a

// Rust source line 472
/// preview window where it shows extra information.

// Rust source line 497
/// A picker similar to [`list()`](Self::list) (variable-height rows) but with

// Rust source line 498
/// a preview window. Use this instead of [`uniform_list_with_preview()`](Self::uniform_list_with_preview)

// Rust source line 499
/// when [`PickerDelegate::render_match`] can return rows of different heights

// Rust source line 500
/// (e.g. section headers and separators interleaved with matches).

// Rust source line 551
/// A picker, which displays its matches using `gpui::uniform_list`, all matches should have the same height.

// Rust source line 552
/// If `PickerDelegate::render_match` can return items with different heights, use `Picker::list`.

// Rust source line 563
/// A picker, which displays its matches using `gpui::list`, matches can have different heights.

// Rust source line 564
/// The picker allows the user to perform search items by text.

// Rust source line 565
/// If `PickerDelegate::render_match` only returns items with the same height, use `Picker::uniform_list` as its implementation is optimized for that.

// Rust source line 572
/// A picker, which displays its matches using `gpui::list`, matches can have different heights.

// Rust source line 573
/// The picker allows the user to perform search items by text.

// Rust source line 574
/// If `PickerDelegate::render_match` only returns items with the same height, use `Picker::uniform_list` as its implementation is optimized for that.

// Rust source line 606
// Every picker opens at the standard "simple" size: a fixed width and a

// Rust source line 607
// standard max height it shrinks below when there's little content.

// Rust source line 608
// Showing a preview expands it to the larger "telescope" size (see

// Rust source line 609
// `default_shape_for_layout`).

// Rust source line 616
// For a plain picker the whole-picker minimum is just its opening width,

// Rust source line 617
// so it can't be resized/clamped narrower than it opens. Preview pickers

// Rust source line 618
// keep the standard per-pane minimums.

// Rust source line 648
// give delegate the initial preview layout

// Rust source line 656
// give the delegate 4ms to render the first set of suggestions.

// Rust source line 673
/// Overrides the width the picker opens at (and resets to). Plain pickers

// Rust source line 674
/// default to [`DEFAULT_MODAL_WIDTH`]; only call this for pickers that need a

// Rust source line 675
/// different width (e.g. narrow popover selectors).

// Rust source line 676
///

// Rust source line 677
/// For a plain (no-preview) picker the opening width is also its minimum, so

// Rust source line 678
/// it can't be resized or clamped narrower than it opens.

// Rust source line 685
// A plain picker's whole-picker minimum tracks its opening width. Preview

// Rust source line 686
// pickers keep the standard per-pane minimums.

// Rust source line 695
/// Overrides the picker's max height. Plain pickers default to

// Rust source line 696
/// [`DEFAULT_MODAL_MAX_HEIGHT`] and shrink below it to fit their content;

// Rust source line 697
/// only call this for pickers that want a different cap (e.g. the outline

// Rust source line 698
/// view, which is taller).

// Rust source line 708
/// Whether the live shape still reflects the hidden-layout default, i.e. it

// Rust source line 709
/// was not restored from a persisted size and currently opens with no

// Rust source line 710
/// preview. Only then may `initial_width`/`max_height` push their

// Rust source line 711
/// hidden/no-preview defaults onto it; a picker reopened in a preview layout

// Rust source line 712
/// keeps the larger telescope default, which those (smaller) no-preview

// Rust source line 713
/// values must not shrink.

// Rust source line 719
/// Whether the picker fills its full height (preview visible) or shrinks to

// Rust source line 720
/// fit its content, treating the height as a maximum (no preview visible).

// Rust source line 732
/// Controls whether a modal hosting this picker can be revealed again with

// Rust source line 733
/// `workspace::ReopenLastPicker` after it's dismissed. Defaults to `true`;

// Rust source line 734
/// pass `false` to exclude this picker. As a builder, this only takes effect

// Rust source line 735
/// while constructing the picker, before it's opened.

// Rust source line 750
/// Presents the picker as embedded inside a larger container that provides

// Rust source line 751
/// its own chrome and dismissal, rather than the default self-contained

// Rust source line 752
/// modal. Use [`popover`](Self::popover) instead for menu-attached pickers.

// Rust source line 758
/// Presents the picker as a popover surface: it draws its own elevated

// Rust source line 759
/// background (like a modal) but is not resizable. Use this for pickers

// Rust source line 760
/// shown inside a menu/popover.

// Rust source line 770
/// Controls whether the user can drag to resize the picker (and whether its

// Rust source line 771
/// size is persisted). Only applies to modal pickers; no-op otherwise.

// Rust source line 772
/// Defaults to `true` for pickers with a preview and `false` otherwise.

// Rust source line 780
/// Whether the picker draws its own elevated background and dismisses on

// Rust source line 781
/// blur (modals and popovers, but not embedded pickers).

// Rust source line 789
/// Whether the picker can be resized (only ever true for modals).

// Rust source line 830
/// Handles the selecting an index, and passing the change to the delegate.

// Rust source line 831
/// If `fallback_direction` is set to `None`, the index will not be selected

// Rust source line 832
/// if the element at that index cannot be selected.

// Rust source line 833
/// If `fallback_direction` is set to

// Rust source line 834
/// `Some(..)`, the next selectable element will be selected in the

// Rust source line 835
/// specified direction (Down or Up), cycling through all elements until

// Rust source line 836
/// finding one that can be selected or returning if there are no selectable elements.

// Rust source line 837
/// If `scroll_to_index` is true, the new selected index will be scrolled into

// Rust source line 838
/// view.

// Rust source line 839
///

// Rust source line 840
/// If some effect is bound to `selected_index_changed`, it will be executed.

// Rust source line 873
// There is no item that can be selected

// Rust source line 1013
// Propagate so `tab` retains its other meanings (e.g.

// Rust source line 1014
// `ConfirmCompletion`) in pickers without multi-select.

// Rust source line 1184
// Opening a footer/search-bar menu blurs the editor; don't

// Rust source line 1185
// dismiss the picker while such a menu is open/focused.

// Rust source line 1236
// This struct ensures that we can synchronously drop the task returned by the

// Rust source line 1237
// delegate's `update_matches` method and the task that the picker is spawning.

// Rust source line 1238
// If we simply capture the delegate's task into the picker's task, when the picker's

// Rust source line 1239
// task gets synchronously dropped, the delegate's task would keep running until

// Rust source line 1240
// the picker's task has a chance of being scheduled, because dropping a task happens

// Rust source line 1241
// asynchronously.

// Rust source line 1326
/// Selects the entire query, so the next keystroke replaces it (and a single

// Rust source line 1327
/// backspace clears it). Matches the buffer search bar's seeded-query behavior.

// Rust source line 1433
// As of this writing, GPUI intercepts `ctrl-[mouse-event]`s on macOS

// Rust source line 1434
// and produces right mouse button events. This matches platforms norms

// Rust source line 1435
// but means that UIs which depend on holding ctrl down (such as the tab

// Rust source line 1436
// switcher) can't be clicked on. Hence, this handler.

// Rust source line 1440
// We specifically want to use the platform key here, as

// Rust source line 1441
// ctrl will already be held down for the tab switcher.

// Rust source line 1459
// Headers and separators cannot be part of the

// Rust source line 1460
// selection, so they get no indicator.

// Rust source line 1505
// Don't let the row's click handler also toggle the item.

// Rust source line 1513
// When the picker shrinks to fit its content, the list infers its size

// Rust source line 1514
// from its items. When it fills its full height (preview visible), the

// Rust source line 1515
// list fills the available space.

// Rust source line 1569
/// To check whether we're rendering vertically instead of

// Rust source line 1570
/// horizontally due to the auto override

// Rust source line 1625
// Restore the size the user last left this layout at, or fall back to the

// Rust source line 1626
// layout's default (simple when hidden, larger when a preview is shown).
