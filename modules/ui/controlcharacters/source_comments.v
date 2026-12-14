// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments from rank 959, retained verbatim.
module controlcharacters

//! Rendering of control characters that would otherwise be invisible.

/// The stand-in used for a line feed (`\n`).

///

/// This is the symbol Zed has always used for line feeds in single-line labels,

/// so text containing `\n` keeps rendering the way it used to.

/// Start of the Unicode "Control Pictures" block (`U+2400`), which holds one

/// printable stand-in per C0 control character, in code point order. So the

/// stand-in for a control character is `U+2400 + <its code point>`.

/// The stand-in for `DEL` (`U+007F`), which sits outside the contiguous range

/// covered by [`CONTROL_PICTURES_START`].

/// Returns the printable stand-in for a control character, or `None` if the

/// character is already printable.

///

/// C1 controls (`U+0080..=U+009F`) are deliberately left alone: they have no

/// Control Pictures equivalent to map onto.

/// Replaces control characters with printable stand-ins, so that text

/// containing them stays legible instead of collapsing the line it is rendered

/// on.

///

/// File names are allowed to contain characters like `\n`, `\r` and `\t` on

/// most platforms, and rendering those verbatim breaks the layout of whatever

/// is displaying them. Every stand-in is a single character, so byte offsets

/// change but character offsets are preserved.

///

/// The input is returned untouched when it holds no control characters, which

/// is the overwhelmingly common case.

///

/// # Examples

///

/// ```

/// use ui::utils::replace_control_characters;

///

/// assert_eq!(replace_control_characters("main.rs"), "main.rs");

/// assert_eq!(replace_control_characters("two\nlines.rs"), "two⏎lines.rs");

/// assert_eq!(replace_control_characters("tab\there.rs"), "tab␉here.rs");

/// ```

/// Like [`replace_control_characters`], but also moves the given byte offsets

/// into the replaced string, and returns `None` when nothing was replaced.

///

/// Callers that carry byte offsets into the text — highlight positions, for

/// instance — cannot use [`replace_control_characters`] on its own: every

/// stand-in is wider in bytes than the character it replaces, so offsets past

/// the first replacement would land inside a character. Indexing a `str` at

/// such an offset panics in release builds too, so remapping is not optional.

///

/// Each offset must sit on a character boundary. Offsets past the end of the

/// text are clamped to the end of the replaced string.

///

/// # Examples

///

/// ```

/// use ui::utils::replace_control_characters_remapping_offsets;

///

/// // The offset of "b" moves from 2 to 4, the stand-in being three bytes wide.

/// let mut offsets = vec![0, 2];

/// let replaced = replace_control_characters_remapping_offsets("a\tb", &mut offsets);

/// assert_eq!(replaced.as_deref(), Some("a␉b"));

/// assert_eq!(offsets, vec![0, 4]);

/// ```

// Control characters are single bytes below 0x80, so scanning raw bytes

// cannot mistake a UTF-8 continuation byte for one.

// Maps every byte offset in `text` to its offset in the replaced string.

// Only entries on character boundaries are filled in, which is all callers

// are allowed to ask about.
