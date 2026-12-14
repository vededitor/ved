// SPDX-License-Identifier: GPL-3.0-or-later
// Upstream comments from crates/agent_ui/src/unicode_confusables.rs.
module unicodeconfusables

// //! Detection of "surprising" Unicode characters in the domains and paths shown
// //! in sandbox privilege-escalation prompts.
// //!
// //! Homoglyph/confusable attacks (a Cyrillic `а` standing in for a Latin `a`),
// //! invisible characters (zero-width spaces), and bidirectional overrides can
// //! make a requested domain or path look like something it is not, tricking the
// //! user into granting access to the wrong target. Domains reach the prompt in
// //! Punycode (`xn--…`) ASCII form, so a lookalike host is decoded back to
// //! Unicode before scanning; paths are scanned as they are displayed.
// /// Why a character in a domain or path is considered surprising.
// /// A bidirectional control that can visually reorder surrounding text (for
// /// example U+202E RIGHT-TO-LEFT OVERRIDE) — the classic "Trojan Source"
// /// trick.
// /// A zero-width, invisible, or non-ASCII whitespace formatting character.
// /// A visible non-ASCII character that can be confused with ASCII (a
// /// homoglyph) or that mixes an unexpected script into otherwise-ASCII text.
// /// A single surprising character discovered while scanning a domain or path.
// /// A human-readable, one-line description for the approval banner, such as
// /// `‘а’ (U+0430 Cyrillic)` or `U+202E right-to-left override`.
// // Bidi controls and invisible characters have no meaningful glyph to
// // show (and printing them could itself reorder the banner text), so
// // we render only the codepoint and a name.
// /// Scan a raw string for surprising Unicode characters, returning each distinct
// /// offending character once, in order of first appearance.
// /// Scan a host for surprising characters, first decoding any IDN/Punycode
// /// (`xn--…`) labels back to Unicode so a lookalike domain that reaches us as
// /// ASCII is still caught. Returns the decoded (Unicode) host — which is what the
// /// banner shows the user — alongside the findings. When nothing is surprising
// /// the returned host equals the input.
// // `domain_to_unicode` never fails destructively: on error it still returns a
// // best-effort decoding, which is exactly what we want to scan and show.
// // ARABIC LETTER MARK
// // LEFT-TO-RIGHT MARK
// // RIGHT-TO-LEFT MARK
// // LRE, RLE, PDF, LRO, RLO
// // LRI, RLI, FSI, PDI
// // SOFT HYPHEN
// // MONGOLIAN VOWEL SEPARATOR
// // ZERO WIDTH SPACE
// // ZERO WIDTH NON-JOINER
// // ZERO WIDTH JOINER
// // WORD JOINER
// // invisible math operators
// // ZERO WIDTH NO-BREAK SPACE (BOM)
// // Any remaining control/format character (categories Cc/Cf) is
// // invisible for our purposes.
// // NO-BREAK SPACE
// // OGHAM SPACE MARK
// // EN QUAD … HAIR SPACE
// // NARROW NO-BREAK SPACE
// // MEDIUM MATHEMATICAL SPACE
// // IDEOGRAPHIC SPACE
// /// Friendly names for the invisible/bidi characters most likely to show up in an
// /// attack, so the banner reads better than a bare codepoint.
