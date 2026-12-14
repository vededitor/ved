module webcanvasfallback

// Original production comment inventory.
//! Eligibility only for independent, horizontal Canvas fallback of a complete
//! extended grapheme. Callers must still check whether bundled shaping supplies
//! the requested glyph and presentation; eligibility alone does not override it.
//!
//! This is intentionally not a Unicode sequence validator or an RGI emoji database.
//! Han variation selectors are checked structurally, not against the IVD registry.
//! Emoji selectors are checked against the Emoji property, not the registered
//! variation-sequence list. Eligibility does not guarantee browser coverage.
//! Flags accept two regional indicators, not only assigned country codes. ZWJ
//! support is limited to person/profession pairs and a small explicit allowlist;
//! tags are limited to the three subdivision flags. Other sequences stay on Cosmic.
/// Controls browser-font fallback when loaded fonts lack a glyph or its emoji presentation.
/// Use only fonts loaded into GPUI.
/// Use Canvas for eligible emoji, including missing text-presentation symbols.
/// Also allow approximate independent rendering of eligible horizontal CJK text.
/// A supported grapheme assumed to be independently renderable.
/// Whether this is an emoji-capable grapheme, independent of its presentation.
/// Whether to request emoji presentation instead of ordinary text presentation.
/// Returns a presentation only when `grapheme` is exactly one supported extended
/// grapheme cluster. No normalization, splitting, or font-coverage decision occurs.
// The script/category checks exclude unassigned holes; the ranges exclude
// Han radicals, iteration marks, and other non-ideographic Han characters.
