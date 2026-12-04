module languagesettings

// Complete source comment ledger. Source references are mapped in the module guide.

// Rust line 1
// Provides `language`-related settings.
// Rust line 30
// Returns the settings for all languages from the provided file.
// Rust line 42
// The settings for all languages.
// Rust line 45
// The edit prediction settings.
// Rust line 58
// The settings for a particular language.
// Rust line 61
// How many columns a tab should occupy.
// Rust line 63
// Whether to indent lines using tab characters, as opposed to multiple
// Rust line 64
// spaces.
// Rust line 66
// How to soft-wrap long lines of text.
// Rust line 68
// How to indent soft-wrapped continuation lines.
// Rust line 70
// The column at which to soft-wrap lines, for buffers where soft-wrap
// Rust line 71
// is enabled.
// Rust line 73
// Whether to show wrap guides (vertical rulers) in the editor.
// Rust line 74
// Setting this to true will show a guide at the 'preferred_line_length' value
// Rust line 75
// if softwrap is set to 'preferred_line_length', and will show any
// Rust line 76
// additional guides as specified by the 'wrap_guides' setting.
// Rust line 78
// Character counts at which to show wrap guides (vertical rulers) in the editor.
// Rust line 80
// Indent guide related settings.
// Rust line 82
// Whether or not to perform a buffer format before saving.
// Rust line 84
// Whether or not to remove any trailing whitespace from lines of a buffer
// Rust line 85
// before saving it.
// Rust line 87
// Whether or not to ensure there's a single newline at the end of a buffer
// Rust line 88
// when saving it.
// Rust line 90
// How line endings are initialized for new files and normalized during
// Rust line 91
// format and save.
// Rust line 93
// How to perform a buffer format.
// Rust line 95
// Zed's Prettier integration settings.
// Rust line 97
// Whether to automatically close JSX tags.
// Rust line 99
// Whether to use language servers to provide code intelligence.
// Rust line 101
// The list of language servers to use (or disable) for this language.
// Rust line 102
//
// Rust line 103
// This array should consist of language server IDs, as well as the following
// Rust line 104
// special tokens:
// Rust line 105
// - `"!<language_server_id>"` - A language server ID prefixed with a `!` will be disabled.
// Rust line 106
// - `"..."` - A placeholder to refer to the **rest** of the registered language servers for this language.
// Rust line 108
// Controls how semantic tokens from language servers are used for syntax highlighting.
// Rust line 110
// Controls whether folding ranges from language servers are used instead of
// Rust line 111
// tree-sitter and indent-based folding.
// Rust line 113
// Controls the source of document symbols used for outlines and breadcrumbs.
// Rust line 115
// Controls where the `editor::Rewrap` action is allowed for this language.
// Rust line 116
//
// Rust line 117
// Note: This setting has no effect in Vim mode, as rewrap is already
// Rust line 118
// allowed everywhere.
// Rust line 120
// Controls whether edit predictions are shown immediately (true)
// Rust line 121
// or manually by triggering `editor::ShowEditPrediction` (false).
// Rust line 123
// Disable edit predictions in these language scopes, such as "comment" and
// Rust line 124
// "string".
// Rust line 125
//
// Rust line 126
// Use `"..."` to add scopes without repeating the inherited list. In project
// Rust line 127
// settings, it extends the user or parent configuration value. In
// Rust line 128
// language-specific settings, it extends the scopes inherited by that
// Rust line 129
// language. Omit `"..."` to replace the inherited list.
// Rust line 130
//
// Rust line 131
// Inherited scopes are inserted at `"..."`, and duplicates keep their first
// Rust line 132
// occurrence.
// Rust line 133
//
// Rust line 134
// Set `[]` to clear the inherited list. Omit this setting to inherit it unchanged.
// Rust line 136
// Whether to show tabs and spaces in the editor.
// Rust line 138
// Visible characters used to render whitespace when show_whitespaces is enabled.
// Rust line 140
// Whether to start a new line with a comment when a previous line is a comment as well.
// Rust line 142
// Whether to continue markdown lists when pressing enter.
// Rust line 144
// Whether to indent list items when pressing tab after a list marker.
// Rust line 146
// Inlay hint related settings.
// Rust line 148
// Whether to automatically close brackets.
// Rust line 150
// Whether to automatically surround text with brackets.
// Rust line 152
// Whether to use additional LSP queries to format (and amend) the code after
// Rust line 153
// every "trigger" symbol input, defined by LSP server capabilities.
// Rust line 155
// Controls automatic indentation behavior when typing.
// Rust line 157
// Whether indentation of pasted content should be adjusted based on the context.
// Rust line 159
// Controls how the editor handles the autoclosed characters.
// Rust line 161
// Which code actions to run on save
// Rust line 163
// Whether to perform linked edits
// Rust line 165
// Task configuration for this language.
// Rust line 167
// Whether to pop the completions menu while typing in an editor without
// Rust line 168
// explicitly requesting it.
// Rust line 170
// Whether to display inline and alongside documentation for items in the
// Rust line 171
// completions menu.
// Rust line 173
// Completion settings for this language.
// Rust line 175
// Preferred debuggers for this language.
// Rust line 177
// Whether to enable word diff highlighting in the editor.
// Rust line 178
//
// Rust line 179
// When enabled, changed words within modified lines are highlighted
// Rust line 180
// to show exactly what changed.
// Rust line 181
//
// Rust line 182
// Default: `true`
// Rust line 184
// Whether to use tree-sitter bracket queries to detect and colorize the brackets in the editor.
// Rust line 190
// Controls how words are completed.
// Rust line 191
// For large documents, not all words may be fetched for completion.
// Rust line 192
//
// Rust line 193
// Default: `fallback`
// Rust line 195
// How many characters has to be in the completions query to automatically show the words-based completions.
// Rust line 196
// Before that value, it's still possible to trigger the words-based completion manually with the corresponding editor command.
// Rust line 197
//
// Rust line 198
// Default: 3
// Rust line 200
// Whether to fetch LSP completions or not.
// Rust line 201
//
// Rust line 202
// Default: true
// Rust line 204
// When fetching LSP completions, determines how long to wait for a response of a particular server.
// Rust line 205
// When set to 0, waits indefinitely.
// Rust line 206
//
// Rust line 207
// Default: 0
// Rust line 209
// Controls how LSP completions are inserted.
// Rust line 210
//
// Rust line 211
// Default: "replace_suffix"
// Rust line 215
// The settings for indent guides.
// Rust line 218
// Whether to display indent guides in the editor.
// Rust line 219
//
// Rust line 220
// Default: true
// Rust line 222
// The width of the indent guides in pixels, between 1 and 10.
// Rust line 223
//
// Rust line 224
// Default: 1
// Rust line 226
// The width of the active indent guide in pixels, between 1 and 10.
// Rust line 227
//
// Rust line 228
// Default: 1
// Rust line 230
// Determines how indent guides are colored.
// Rust line 231
//
// Rust line 232
// Default: Fixed
// Rust line 234
// Determines how indent guide backgrounds are colored.
// Rust line 235
//
// Rust line 236
// Default: Disabled
// Rust line 241
// Returns the clamped line width in pixels for an indent guide based on
// Rust line 242
// whether it is active, or `None` when line coloring is disabled.
// Rust line 258
// Extra task variables to set for a particular language.
// Rust line 261
// Use LSP tasks over Zed language extension ones.
// Rust line 262
// If no LSP tasks are returned due to error/timeout or regular execution,
// Rust line 263
// Zed language extension tasks will be used instead.
// Rust line 264
//
// Rust line 265
// Other Zed tasks will still be shown:
// Rust line 266
// * Zed task from either of the task config file
// Rust line 267
// * Zed task from history (e.g. one-off task was spawned before)
// Rust line 271
// Allows to enable/disable formatting with Prettier
// Rust line 272
// and configure default Prettier, used when no project-level Prettier installation is found.
// Rust line 273
// Prettier formatting is disabled by default.
// Rust line 276
// Enables or disables formatting with Prettier for a given language.
// Rust line 279
// Forces Prettier integration to use a specific parser name when formatting files with the language.
// Rust line 282
// Forces Prettier integration to use specific plugins when formatting files with the language.
// Rust line 283
// The default Prettier will be installed with these plugins.
// Rust line 286
// Default Prettier options, in the format as in package.json section for Prettier.
// Rust line 287
// If project installs Prettier via its package.json, these options will be ignored.
// Rust line 381
// Returns the customized list of language servers from the list of
// Rust line 382
// available language servers.
// Rust line 430
// The settings for inlay hints.
// Rust line 433
// Global switch to toggle hints on and off.
// Rust line 434
//
// Rust line 435
// Default: false
// Rust line 437
// Global switch to toggle inline values on and off when debugging.
// Rust line 438
//
// Rust line 439
// Default: true
// Rust line 441
// Whether type hints should be shown.
// Rust line 442
//
// Rust line 443
// Default: true
// Rust line 445
// Whether parameter hints should be shown.
// Rust line 446
//
// Rust line 447
// Default: true
// Rust line 449
// Whether other hints should be shown.
// Rust line 450
//
// Rust line 451
// Default: true
// Rust line 453
// Whether to show a background for inlay hints.
// Rust line 454
//
// Rust line 455
// If set to `true`, the background will use the `hint.background` color
// Rust line 456
// from the current theme.
// Rust line 457
//
// Rust line 458
// Default: false
// Rust line 460
// Whether or not to debounce inlay hints updates after buffer edits.
// Rust line 461
//
// Rust line 462
// Set to 0 to disable debouncing.
// Rust line 463
//
// Rust line 464
// Default: 700
// Rust line 466
// Whether or not to debounce inlay hints updates after buffer scrolls.
// Rust line 467
//
// Rust line 468
// Set to 0 to disable debouncing.
// Rust line 469
//
// Rust line 470
// Default: 50
// Rust line 472
// Toggles inlay hints (hides or shows) when the user presses the modifiers specified.
// Rust line 473
// If only a subset of the modifiers specified is pressed, hints are not toggled.
// Rust line 474
// If no modifiers are specified, this is equivalent to `None`.
// Rust line 475
//
// Rust line 476
// Default: None
// Rust line 481
// Returns the kinds of inlay hints that are enabled based on the settings.
// Rust line 497
// The settings for edit predictions, such as [GitHub Copilot](https://github.com/features/copilot).
// Rust line 500
// Whether to show the edit prediction button in the status bar.
// Rust line 502
// The provider that supplies edit predictions.
// Rust line 504
// Disable edit predictions for files matching these glob patterns.
// Rust line 505
//
// Rust line 506
// Use `"..."` to add patterns without repeating Zed's defaults. In project
// Rust line 507
// settings, it extends the user or parent configuration value. Omit
// Rust line 508
// `"..."` to replace the inherited list.
// Rust line 509
//
// Rust line 510
// ```json
// Rust line 511
// {
// Rust line 512
//   "edit_predictions": {
// Rust line 513
//     "disabled_globs": ["**/build/**", "..."]
// Rust line 514
//   }
// Rust line 515
// }
// Rust line 516
// ```
// Rust line 517
//
// Rust line 518
// Inherited patterns are inserted at `"..."`, and duplicates keep their first
// Rust line 519
// occurrence.
// Rust line 520
//
// Rust line 521
// Set `[]` to clear the inherited list. Omit this setting to inherit it unchanged.
// Rust line 522
//
// Rust line 523
// Relative patterns are matched against paths relative to the worktree root.
// Rust line 524
// Absolute patterns are matched against absolute paths. A leading `~` is
// Rust line 525
// expanded to your home folder.
// Rust line 527
// Configures how edit predictions are displayed in the buffer.
// Rust line 529
// Settings specific to GitHub Copilot.
// Rust line 531
// Settings specific to Codestral.
// Rust line 533
// Settings specific to Ollama.
// Rust line 535
// Settings specific to using custom OpenAI-compatible servers for edit prediction.
// Rust line 537
// Settings specific to Zed's Edit Predictions provider.
// Rust line 539
// Settings specific to the Mercury Edit Predictions provider.
// Rust line 541
// Controls whether training data collection is enabled.
// Rust line 542
//
// Rust line 543
// `Default` means the value stored in the legacy KV store is used as a fallback,
// Rust line 544
// preserving existing users' choices without a migration.
// Rust line 549
// Returns whether edit predictions are enabled for the given path.
// Rust line 561
// Returns the configured debounce delay for the given provider.
// Rust line 581
// Returns the configured debounce delay for the active prediction delegate.
// Rust line 582
//
// Rust line 583
// The Zed edit-prediction delegate handles multiple settings providers
// Rust line 584
// (Zed, Mercury, Ollama, OpenAI-compatible), so it is identified by name
// Rust line 585
// and then uses the currently configured provider to resolve the delay.
// Rust line 604
// HTTP/HTTPS proxy to use for Copilot.
// Rust line 606
// Disable certificate verification for proxy (not recommended).
// Rust line 608
// Whether the Copilot Next Edit Suggestions feature is enabled.
// Rust line 610
// Automatic prediction debounce delay.
// Rust line 616
// Model to use for completions.
// Rust line 618
// Maximum tokens to generate.
// Rust line 620
// Custom API URL to use for Codestral.
// Rust line 622
// Automatic prediction debounce delay.
// Rust line 628
// Automatic prediction debounce delay.
// Rust line 632
// Settings specific to the Mercury Edit Predictions provider.
// Rust line 635
// Automatic prediction debounce delay.
// Rust line 641
// Model to use for completions.
// Rust line 643
// Maximum tokens to generate.
// Rust line 645
// Custom API URL to use for Ollama.
// Rust line 647
// The prompt format to use for completions. When `None`, the format
// Rust line 648
// will be derived from the model name at request time.
// Rust line 650
// Automatic prediction debounce delay.
// Rust line 673
// NOTE: make latest version default when adding
// Rust line 697
// Returns the [`LanguageSettings`] for the language with the specified name.
// Rust line 723
// Returns whether edit predictions are enabled for the given path.
// Rust line 728
// Returns whether edit predictions are enabled for the given language and path.
// Rust line 734
// Returns the edit predictions preview mode for the given language and path.
// Rust line 814
// Avoid re-enabling destructive whitespace trimming when Zed settings have
// Rust line 815
// disabled it, e.g. for Markdown hard breaks.
