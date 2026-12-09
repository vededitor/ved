// SPDX-License-Identifier: GPL-3.0-or-later
module uiavatar

// Verbatim source commentary; native GPUI interfaces are typed V adapters.
/// An element that renders a user avatar with customizable appearance options.
///
/// # Examples
///
/// ```
/// use ui::Avatar;
///
/// Avatar::new("path/to/image.png")
///     .grayscale(true)
///     .border_color(gpui::red());
/// ```
/// Creates a new avatar element with the specified image source.
/// Applies a grayscale filter to the avatar image.
///
/// # Examples
///
/// ```
/// use ui::Avatar;
///
/// let avatar = Avatar::new("path/to/image.png").grayscale(true);
/// ```
/// Sets the border color of the avatar.
///
/// This might be used to match the border to the background color of
/// the parent element to create the illusion of cropping another
/// shape underneath (for example in face piles.)
/// Size overrides the avatar size. By default they are 1rem.
/// Sets the current indicator to be displayed on the avatar, if any.
/// The audio status of an player, for use in representing
/// their status visually on their avatar.
/// The player's microphone is muted.
/// The player's microphone is muted, and collaboration audio is disabled.
/// An indicator that shows the audio status of a player.
/// Creates a new `AvatarAudioStatusIndicator`
/// Sets the tooltip for the indicator.
/// Represents the availability status of a collaborator.
/// Represents the availability and presence status of a collaborator.
/// Creates a new indicator
/// Sets the size of the [`Avatar`](crate::Avatar) this indicator appears on.
// HACK: non-integer sizes result in oval indicators.
// View this component preview using `workspace: open component-preview`
