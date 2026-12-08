module predictioncontextcore
// Compute byte distance from cursor to each identifier, then sort by
// distance so we can assign ordinal ranks. Identifiers at the same
// distance share the same rank.
// Only the closest `MAX_CONTEXT_IDENTIFIER_COUNT` identifiers are
// used below, so select that prefix instead of fully sorting.
// tombi LSP for toml will open a scratch buffer with the JSON schema of
// the toml file when a goto type definition is requested
// If the target range is large, it likely means we requested the definition of an entire module.
// For individual definitions, the target range should be small as it only covers the symbol.
/// Gets all of the identifiers that are present in the given line, and its containing
/// outline items.
// Search for identifiers on lines adjacent to the cursor.
// Search for identifiers mentioned in headers/signatures of containing outline items.
// do fetch `<Component />`, model probably understands `<div>`, but needs info for user defined components
