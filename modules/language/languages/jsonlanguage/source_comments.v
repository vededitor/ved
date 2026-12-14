module jsonlanguage

// Original logic/API comments with source locations.

// Source line 295
// This can be viewed via `dev: open language server logs` -> `json-language-server` ->

// Source line 296
// `Server Info`

// Source line 346
/// json-language-server quotes `filterText` (`"status_bar"`), or the label of items

// Source line 347
/// without one (`"dark"`), but the completion query never includes the opening

// Source line 348
/// quote, which skews fuzzy match scores.
