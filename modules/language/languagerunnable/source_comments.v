module languagerunnable

/// The subset of `RunnableCapture` that's meaningful to resolvers.
/// `overlaps` rejects empty ranges, so handle a zero-width `offset_range` (cursor) separately.
// A runnable has one range, even when its query pattern contributes multiple tags.
