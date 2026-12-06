module webrunreplacements

// Original production comment inventory.
// Paint-only run boundaries must not split a fallback grapheme.
/// Ranges refer to the original flattened glyph stream and must be sorted,
/// non-overlapping, nonempty, and in bounds.
// Every destination is at or after its source. Expanding from the right
// therefore cannot overwrite an original run that still needs processing.
