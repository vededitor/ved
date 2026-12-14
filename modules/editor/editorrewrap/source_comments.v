module editorrewrap

// Complete pinned production comment inventory.

/// single line comment, with prefix for line

/// single line within a block comment, with prefix for line

/// a single line of a block comment that includes the initial delimiter

/// a single line of a block comment that includes the ending delimiter

// Split selections to respect paragraph, indent, and comment prefix boundaries.

// we are within a comment syntax node, but we don't

// yet know what kind of comment: block, doc or line

// we not in an overridden comment node, but we may

// be within a non-overridden line comment node

// Skip selections that overlap with a range that has already been rewrapped.

// TODO: should always use char-based diff while still supporting cursor behavior that

// matches vim.

/// Tokenizes a string into runs of text that should stick together, or that is whitespace.

/// Yields a span, the count of graphemes in the token, and whether it was

/// whitespace. Note that it also breaks at word boundaries.

// Keep a single whitespace grapheme as-is
