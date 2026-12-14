// SPDX-License-Identifier: GPL-3.0-or-later
module uiscrollbar

// Exact source comment ledger; production Rust lines 1–1734.

// Rust source line 38
/// When to show the scrollbar in the editor.

// Rust source line 39
///

// Rust source line 40
/// Default: auto

// Rust source line 44
/// Show the scrollbar if there's important information or

// Rust source line 45
/// follow the system's configured behavior.

// Rust source line 48
/// Match the system's configured behavior.

// Rust source line 50
/// Always show the scrollbar.

// Rust source line 52
/// Never show the scrollbar.

// Rust source line 108
/// The scrollbar tracks are rounded to fit the element's corner radii and borders,

// Rust source line 109
/// which are read when this is called, so set them beforehand.

// Rust source line 119
// TODO: account for these cases properly

// Rust source line 120
// #[track_caller]

// Rust source line 121
// fn horizontal_scrollbar(self, window: &mut Window, cx: &mut App) -> Self::Output {

// Rust source line 122
//     self.custom_scrollbars(

// Rust source line 123
//         Scrollbars::new(ScrollAxes::Horizontal).ensure_id(core::panic::Location::caller()),

// Rust source line 124
//         window,

// Rust source line 125
//         cx,

// Rust source line 126
//     )

// Rust source line 127
// }

// Rust source line 129
// #[track_caller]

// Rust source line 130
// fn vertical_scrollbar(self, window: &mut Window, cx: &mut App) -> Self::Output {

// Rust source line 131
//     self.custom_scrollbars(

// Rust source line 132
//         Scrollbars::new(ScrollAxes::Vertical).ensure_id(core::panic::Location::caller()),

// Rust source line 133
//         window,

// Rust source line 134
//         cx,

// Rust source line 135
//     )

// Rust source line 136
// }

// Rust source line 199
// We know this ID stays consistent as long as the element is rendered for

// Rust source line 200
// consecutive frames, which is sufficient for our use case here

// Rust source line 211
/// Content masks are rectangular, so the parent's rounded corners don't clip the track.

// Rust source line 212
/// Rounding the track by the parent's inner radii keeps it from showing past the parent's border.

// Rust source line 290
// impl WithScrollbar for UniformList {

// Rust source line 291
//     type Output = Self;

// Rust source line 293
//     #[track_caller]

// Rust source line 294
//     fn custom_scrollbars<S, T>(

// Rust source line 295
//         self,

// Rust source line 296
//         config: Scrollbars<S, T>,

// Rust source line 297
//         window: &mut Window,

// Rust source line 298
//         cx: &mut App,

// Rust source line 299
//     ) -> Self::Output

// Rust source line 300
//     where

// Rust source line 301
//         S: ScrollbarVisibilitySetting,

// Rust source line 302
//         T: ScrollableHandle,

// Rust source line 303
//     {

// Rust source line 304
//         let scrollbar = get_scrollbar_state(config, std::panic::Location::caller(), window, cx);

// Rust source line 305
//         self.when_some(

// Rust source line 306
//             scrollbar.read_with(cx, |wrapper, cx| {

// Rust source line 307
//                 wrapper

// Rust source line 308
//                     .0

// Rust source line 309
//                     .read(cx)

// Rust source line 310
//                     .handle_to_track::<UniformListScrollHandle>()

// Rust source line 311
//                     .cloned()

// Rust source line 312
//             }),

// Rust source line 313
//             |this, handle| this.track_scroll(handle),

// Rust source line 314
//         )

// Rust source line 315
//         .with_decoration(scrollbar)

// Rust source line 316
//     }

// Rust source line 317
// }

// Rust source line 486
/// Notify the current context whenever this scrollbar gets a scroll event

// Rust source line 492
/// Set a parent model which should be notified whenever this scrollbar gets a scroll event.

// Rust source line 677
/// Lets scrollbars observe settings without `ui` depending on the settings crate.

// Rust source line 689
/// This is used to ensure notifies within the state do not notify the parent

// Rust source line 690
/// unintentionally.

// Rust source line 693
/// A scrollbar state that should be persisted across frames.

// Rust source line 757
/// Schedules a scrollbar auto hide if no auto hide is currently in progress yet.

// Rust source line 1309
// Rounded style needs a bit of padding, whereas for editor scrollbars,

// Rust source line 1310
// we want the full length of the track

// Rust source line 1529
// Quad radii are clamped to half the quad's size, so a thin track

// Rust source line 1530
// can't follow a larger parent curve. Paint a quad thick enough

// Rust source line 1531
// to hold the full radii and crop it back to the track.

// Rust source line 1562
// Painted separately because the crop would remove a border on the extended quad.
