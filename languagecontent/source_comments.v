// SPDX-License-Identifier: GPL-3.0-or-later
module languagecontent

// Exact production comments, in original source order. Field/type codecs preserve
// the documented settings behavior. Rust doc-comment markers are retained.

// Rust source line 14
/// The state of the modifier keys at some point in time
// Rust source line 17
/// The control key
// Rust source line 20
/// The alt key
// Rust source line 21
/// Sometimes also known as the 'meta' key
// Rust source line 24
/// The shift key
// Rust source line 27
/// The command key, on macos
// Rust source line 28
/// the windows key, on windows
// Rust source line 29
/// the super key, on linux
// Rust source line 32
/// The function key
// Rust source line 40
/// The edit prediction settings.
// Rust source line 42
/// The default language settings.
// Rust source line 45
/// The settings for individual languages.
// Rust source line 48
/// Settings for associating file extensions and filenames
// Rust source line 49
/// with languages.
// Rust source line 64
// A user's global settings override the default global settings and
// Rust source line 65
// all default language-specific settings.
// Rust source line 73
// A user's language-specific settings override default language-specific settings.
// Rust source line 88
/// The provider that supplies edit predictions.
// Rust source line 118
/// The contents of the edit prediction settings.
// Rust source line 122
/// Whether to show the edit prediction button in the status bar.
// Rust source line 123
///
// Rust source line 124
/// Default: true
// Rust source line 126
/// Determines which edit prediction provider to use.
// Rust source line 128
/// Disable edit predictions for files matching these glob patterns.
// Rust source line 129
///
// Rust source line 130
/// Use `"..."` to add patterns without repeating Zed's defaults. In project
// Rust source line 131
/// settings, it extends the user or parent configuration value. Omit
// Rust source line 132
/// `"..."` to replace the inherited list.
// Rust source line 133
///
// Rust source line 134
/// ```json
// Rust source line 135
/// {
// Rust source line 136
///   "edit_predictions": {
// Rust source line 137
///     "disabled_globs": ["**/build/**", "..."]
// Rust source line 138
///   }
// Rust source line 139
/// }
// Rust source line 140
/// ```
// Rust source line 141
///
// Rust source line 142
/// Inherited patterns are inserted at `"..."`, and duplicates keep their first
// Rust source line 143
/// occurrence.
// Rust source line 144
///
// Rust source line 145
/// Set `[]` to clear the inherited list. Omit this setting to inherit it unchanged.
// Rust source line 146
///
// Rust source line 147
/// Relative patterns are matched against paths relative to the worktree root.
// Rust source line 148
/// Absolute patterns are matched against absolute paths. A leading `~` is
// Rust source line 149
/// expanded to your home folder.
// Rust source line 151
/// The mode used to display edit predictions in the buffer.
// Rust source line 152
/// Provider support required.
// Rust source line 154
/// Settings specific to GitHub Copilot.
// Rust source line 156
/// Settings specific to Codestral.
// Rust source line 158
/// Settings specific to Ollama.
// Rust source line 160
/// Settings specific to using custom OpenAI-compatible servers for edit prediction.
// Rust source line 162
/// Settings specific to Zed's Edit Predictions provider.
// Rust source line 164
/// Settings specific to the Mercury Edit Predictions provider.
// Rust source line 166
/// Controls whether Zed may collect training data when using Zed's Edit Predictions.
// Rust source line 167
/// Data is only ever captured for files in projects that are detected as open source.
// Rust source line 168
///
// Rust source line 169
/// - `"default"`: use the preference previously set via the status-bar toggle,
// Rust source line 170
///   or false if no preference has been stored.
// Rust source line 171
/// - `"yes"`: allow data collection for files in open-source projects.
// Rust source line 172
/// - `"no"`: never allow data collection.
// Rust source line 179
/// Api URL to use for completions.
// Rust source line 180
///
// Rust source line 181
/// Default: ""
// Rust source line 183
/// The prompt format to use for completions. Set to `""` to have the format be derived from the model name.
// Rust source line 184
///
// Rust source line 185
/// Default: ""
// Rust source line 187
/// The name of the model.
// Rust source line 188
///
// Rust source line 189
/// Default: ""
// Rust source line 191
/// Maximum tokens to generate for FIM models and self-hosted Sweep rewrite responses.
// Rust source line 192
///
// Rust source line 193
/// Default: 256
// Rust source line 195
/// The debounce delay in milliseconds before automatically requesting a prediction
// Rust source line 196
/// after typing stops. Set to 0 to request predictions immediately.
// Rust source line 197
///
// Rust source line 198
/// Default: 0
// Rust source line 236
/// Enterprise URI shared by Copilot Chat and edit predictions.
// Rust source line 237
///
// Rust source line 238
/// Default: none
// Rust source line 245
/// HTTP/HTTPS proxy to use for Copilot.
// Rust source line 246
///
// Rust source line 247
/// Default: none
// Rust source line 249
/// Disable certificate verification for the proxy (not recommended).
// Rust source line 250
///
// Rust source line 251
/// Default: false
// Rust source line 253
/// Whether the Copilot Next Edit Suggestions feature is enabled.
// Rust source line 254
///
// Rust source line 255
/// Default: true
// Rust source line 257
/// The debounce delay in milliseconds before automatically requesting a prediction
// Rust source line 258
/// after typing stops. Set to 0 to request predictions immediately.
// Rust source line 259
///
// Rust source line 260
/// Default: 75
// Rust source line 267
/// Model to use for completions.
// Rust source line 268
///
// Rust source line 269
/// Default: "codestral-latest"
// Rust source line 271
/// Maximum tokens to generate.
// Rust source line 272
///
// Rust source line 273
/// Default: 150
// Rust source line 275
/// Api URL to use for completions.
// Rust source line 276
///
// Rust source line 277
/// Default: "https://codestral.mistral.ai"
// Rust source line 279
/// The debounce delay in milliseconds before automatically requesting a prediction
// Rust source line 280
/// after typing stops. Set to 0 to request predictions immediately.
// Rust source line 281
///
// Rust source line 282
/// Default: 150
// Rust source line 286
/// Settings specific to Zed's Edit Predictions provider.
// Rust source line 290
/// The debounce delay in milliseconds before automatically requesting a prediction
// Rust source line 291
/// after typing stops. Set to 0 to request predictions immediately.
// Rust source line 292
///
// Rust source line 293
/// Default: 0
// Rust source line 297
/// Settings specific to the Mercury Edit Predictions provider.
// Rust source line 301
/// The debounce delay in milliseconds before automatically requesting a prediction
// Rust source line 302
/// after typing stops. Set to 0 to request predictions immediately.
// Rust source line 303
///
// Rust source line 304
/// Default: 0
// Rust source line 308
/// Ollama model name for edit predictions.
// Rust source line 335
/// Model to use for completions.
// Rust source line 336
///
// Rust source line 337
/// Default: none
// Rust source line 339
/// Maximum tokens to generate for FIM models and self-hosted Sweep rewrite responses.
// Rust source line 340
///
// Rust source line 341
/// Default: 256
// Rust source line 343
/// Api URL to use for completions.
// Rust source line 344
///
// Rust source line 345
/// Default: "http://localhost:11434"
// Rust source line 348
/// The prompt format to use for completions. Set to `""` to have the format be derived from the model name.
// Rust source line 349
///
// Rust source line 350
/// Default: ""
// Rust source line 352
/// The debounce delay in milliseconds before automatically requesting a prediction
// Rust source line 353
/// after typing stops. Set to 0 to request predictions immediately.
// Rust source line 354
///
// Rust source line 355
/// Default: 0
// Rust source line 359
/// Controls whether Zed collects training data when using Zed's Edit Predictions.
// Rust source line 376
/// Use the preference previously set via the status-bar toggle, or false
// Rust source line 377
/// if no preference has been stored.
// Rust source line 380
/// Allow Zed to collect training data from open-source projects.
// Rust source line 382
/// Never allow training data collection.
// Rust source line 386
/// The mode in which edit predictions should be displayed.
// Rust source line 403
/// If provider supports it, display inline when holding modifier key (e.g., alt).
// Rust source line 404
/// Otherwise, eager preview is used.
// Rust source line 407
/// Display inline when there are no language server completions available.
// Rust source line 413
/// Controls the soft-wrapping behavior in the editor.
// Rust source line 429
/// Adjusts indentation based on syntax context when typing.
// Rust source line 430
/// Uses tree-sitter to analyze code structure and indent accordingly.
// Rust source line 432
/// Preserve the indentation of the current line when creating new lines,
// Rust source line 433
/// but don't adjust based on syntax context.
// Rust source line 435
/// No automatic indentation. New lines start at column 0.
// Rust source line 439
/// Controls the soft-wrapping behavior in the editor.
// Rust source line 455
/// Prefer a single line generally, unless an overly long line is encountered.
// Rust source line 457
/// Deprecated: use None instead. Left to avoid breaking existing users' configs.
// Rust source line 458
/// Prefer a single line generally, unless an overly long line is encountered.
// Rust source line 460
/// Soft wrap lines that exceed the editor width.
// Rust source line 462
/// Soft wrap line at the preferred line length or the editor width (whichever is smaller).
// Rust source line 543
/// Continuation lines start at column 0.
// Rust source line 545
/// Continuation lines match the original line's indentation.
// Rust source line 548
/// Continuation lines get 1 extra indent level beyond the original.
// Rust source line 550
/// Continuation lines get 2 extra indent levels beyond the original.
// Rust source line 554
/// The settings for a particular language.
// Rust source line 558
/// How many columns a tab should occupy.
// Rust source line 559
///
// Rust source line 560
/// Default: 4
// Rust source line 563
/// Whether to indent lines using tab characters, as opposed to multiple
// Rust source line 564
/// spaces.
// Rust source line 565
///
// Rust source line 566
/// Default: false
// Rust source line 568
/// How to soft-wrap long lines of text.
// Rust source line 569
///
// Rust source line 570
/// Default: none
// Rust source line 572
/// How to indent soft-wrapped continuation lines.
// Rust source line 573
///
// Rust source line 574
/// Default: same
// Rust source line 576
/// The column at which to soft-wrap lines, for buffers where soft-wrap
// Rust source line 577
/// is enabled. The `editor::Rewrap` action also wraps to this column by
// Rust source line 578
/// default, whether or not soft-wrap is enabled.
// Rust source line 579
///
// Rust source line 580
/// Default: 80
// Rust source line 582
/// Whether to show wrap guides in the editor. Setting this to true will
// Rust source line 583
/// show a guide at the 'preferred_line_length' value if softwrap is set to
// Rust source line 584
/// 'preferred_line_length', and will show any additional guides as specified
// Rust source line 585
/// by the 'wrap_guides' setting.
// Rust source line 586
///
// Rust source line 587
/// Default: true
// Rust source line 589
/// Character counts at which to show wrap guides in the editor.
// Rust source line 590
///
// Rust source line 591
/// Default: []
// Rust source line 593
/// Indent guide related settings.
// Rust source line 595
/// Whether or not to perform a buffer format before saving.
// Rust source line 596
///
// Rust source line 597
/// Default: off
// Rust source line 599
/// Whether or not to remove any trailing whitespace from lines of a buffer
// Rust source line 600
/// before saving it.
// Rust source line 601
///
// Rust source line 602
/// Default: true
// Rust source line 604
/// Whether or not to ensure there's a single newline at the end of a buffer
// Rust source line 605
/// when saving it.
// Rust source line 606
///
// Rust source line 607
/// Default: true
// Rust source line 609
/// How line endings should be handled for new files and during format and
// Rust source line 610
/// save operations.
// Rust source line 611
///
// Rust source line 612
/// - `detect`: Detect existing line endings and otherwise use the platform
// Rust source line 613
///   default (`lf` on Unix, `crlf` on Windows).
// Rust source line 614
/// - `prefer_lf`: Prefer LF for new files and files with no existing line
// Rust source line 615
///   ending.
// Rust source line 616
/// - `prefer_crlf`: Prefer CRLF for new files and files with no existing
// Rust source line 617
///   line ending.
// Rust source line 618
/// - `enforce_lf`: Enforce LF during format and save.
// Rust source line 619
/// - `enforce_crlf`: Enforce CRLF during format and save.
// Rust source line 620
///
// Rust source line 621
/// The EditorConfig `end_of_line` property overrides this setting and
// Rust source line 622
/// behaves like `enforce_lf` or `enforce_crlf`.
// Rust source line 623
///
// Rust source line 624
/// Default: detect
// Rust source line 626
/// How to perform a buffer format.
// Rust source line 627
///
// Rust source line 628
/// Default: auto
// Rust source line 630
/// Zed's Prettier integration settings.
// Rust source line 631
/// Allows to enable/disable formatting with Prettier
// Rust source line 632
/// and configure default Prettier, used when no project-level Prettier installation is found.
// Rust source line 633
///
// Rust source line 634
/// Default: off
// Rust source line 636
/// Whether to automatically close JSX tags.
// Rust source line 638
/// Whether to use language servers to provide code intelligence.
// Rust source line 639
///
// Rust source line 640
/// Default: true
// Rust source line 642
/// The list of language servers to use (or disable) for this language.
// Rust source line 643
///
// Rust source line 644
/// This array should consist of language server IDs, as well as the following
// Rust source line 645
/// special tokens:
// Rust source line 646
/// - `"!<language_server_id>"` - A language server ID prefixed with a `!` will be disabled.
// Rust source line 647
/// - `"..."` - A placeholder to refer to the **rest** of the registered language servers for this language.
// Rust source line 648
///
// Rust source line 649
/// Default: ["..."]
// Rust source line 651
/// Controls how semantic tokens from language servers are used for syntax highlighting.
// Rust source line 652
///
// Rust source line 653
/// Options:
// Rust source line 654
/// - "off": Do not request semantic tokens from language servers.
// Rust source line 655
/// - "combined": Use LSP semantic tokens together with tree-sitter highlighting.
// Rust source line 656
/// - "full": Use LSP semantic tokens exclusively, replacing tree-sitter highlighting.
// Rust source line 657
///
// Rust source line 658
/// Default: "off"
// Rust source line 660
/// Controls whether folding ranges from language servers are used instead of
// Rust source line 661
/// tree-sitter and indent-based folding.
// Rust source line 662
///
// Rust source line 663
/// Options:
// Rust source line 664
/// - "off": Use tree-sitter and indent-based folding (default).
// Rust source line 665
/// - "on": Use LSP folding wherever possible, falling back to tree-sitter and indent-based folding when no results were returned by the server.
// Rust source line 666
///
// Rust source line 667
/// Default: "off"
// Rust source line 669
/// Controls the source of document symbols used for outlines and breadcrumbs.
// Rust source line 670
///
// Rust source line 671
/// Options:
// Rust source line 672
/// - "off": Use tree-sitter queries to compute document symbols (default).
// Rust source line 673
/// - "on": Use the language server's `textDocument/documentSymbol` LSP response. When enabled, tree-sitter is not used for document symbols.
// Rust source line 674
///
// Rust source line 675
/// Default: "off"
// Rust source line 677
/// Controls where the `editor::Rewrap` action is allowed for this language.
// Rust source line 678
///
// Rust source line 679
/// Note: This setting has no effect in Vim mode, as rewrap is already
// Rust source line 680
/// allowed everywhere.
// Rust source line 681
///
// Rust source line 682
/// Default: "in_comments"
// Rust source line 684
/// Controls whether edit predictions are shown immediately (true)
// Rust source line 685
/// or manually by triggering `editor::ShowEditPrediction` (false).
// Rust source line 686
///
// Rust source line 687
/// Default: true
// Rust source line 689
/// Disable edit predictions in these language scopes, such as "comment" and
// Rust source line 690
/// "string".
// Rust source line 691
///
// Rust source line 692
/// Default:
// Rust source line 693
///
// Rust source line 694
/// ```json
// Rust source line 695
/// {
// Rust source line 696
///   "edit_predictions_disabled_in": []
// Rust source line 697
/// }
// Rust source line 698
/// ```
// Rust source line 699
///
// Rust source line 700
/// Use `"..."` to add scopes without repeating the inherited list. In project
// Rust source line 701
/// settings, it extends the user or parent configuration value. In
// Rust source line 702
/// language-specific settings, it extends the scopes inherited by that
// Rust source line 703
/// language. Omit `"..."` to replace the inherited list.
// Rust source line 704
///
// Rust source line 705
/// ```json
// Rust source line 706
/// {
// Rust source line 707
///   "edit_predictions_disabled_in": ["comment"],
// Rust source line 708
///   "languages": {
// Rust source line 709
///     "Go": {
// Rust source line 710
///       "edit_predictions_disabled_in": ["string", "..."]
// Rust source line 711
///     }
// Rust source line 712
///   }
// Rust source line 713
/// }
// Rust source line 714
/// ```
// Rust source line 715
///
// Rust source line 716
/// Inherited scopes are inserted at `"..."`, and duplicates keep their first
// Rust source line 717
/// occurrence.
// Rust source line 718
///
// Rust source line 719
/// Set `[]` to clear the inherited list. Omit this setting to inherit it unchanged.
// Rust source line 721
/// Whether to show tabs and spaces in the editor.
// Rust source line 723
/// Visible characters used to render whitespace when show_whitespaces is enabled.
// Rust source line 724
///
// Rust source line 725
/// Default: "•" for spaces, "→" for tabs.
// Rust source line 727
/// Whether to start a new line with a comment when a previous line is a comment as well.
// Rust source line 728
///
// Rust source line 729
/// Default: true
// Rust source line 731
/// Whether to continue markdown lists when pressing enter.
// Rust source line 732
///
// Rust source line 733
/// Default: true
// Rust source line 735
/// Whether to indent list items when pressing tab after a list marker.
// Rust source line 736
///
// Rust source line 737
/// Default: true
// Rust source line 739
/// Inlay hint related settings.
// Rust source line 741
/// Whether to automatically type closing characters for you. For example,
// Rust source line 742
/// when you type '(', Zed will automatically add a closing ')' at the correct position.
// Rust source line 743
///
// Rust source line 744
/// Default: true
// Rust source line 746
/// Whether to automatically surround text with characters for you. For example,
// Rust source line 747
/// when you select text and type '(', Zed will automatically surround text with ().
// Rust source line 748
///
// Rust source line 749
/// Default: true
// Rust source line 751
/// Controls how the editor handles the autoclosed characters.
// Rust source line 752
/// When set to `false`(default), skipping over and auto-removing of the closing characters
// Rust source line 753
/// happen only for auto-inserted characters.
// Rust source line 754
/// Otherwise(when `true`), the closing characters are always skipped over and auto-removed
// Rust source line 755
/// no matter how they were inserted.
// Rust source line 756
///
// Rust source line 757
/// Default: false
// Rust source line 759
/// Whether to use additional LSP queries to format (and amend) the code after
// Rust source line 760
/// every "trigger" symbol input, defined by LSP server capabilities.
// Rust source line 761
///
// Rust source line 762
/// Default: true
// Rust source line 764
/// Which code actions to run on save before the formatter.
// Rust source line 765
/// These are not run if formatting is off.
// Rust source line 766
///
// Rust source line 767
/// Default: {} (or {"source.organizeImports": true} for Go).
// Rust source line 769
/// Whether to perform linked edits of associated ranges, if the language server supports it.
// Rust source line 770
/// For example, when editing opening <html> tag, the contents of the closing </html> tag will be edited as well.
// Rust source line 771
///
// Rust source line 772
/// Default: true
// Rust source line 774
/// Controls automatic indentation behavior when typing.
// Rust source line 775
///
// Rust source line 776
/// - "syntax_aware": Adjusts indentation based on syntax context (default)
// Rust source line 777
/// - "preserve_indent": Preserves current line's indentation on new lines
// Rust source line 778
/// - "none": No automatic indentation
// Rust source line 779
///
// Rust source line 780
/// Default: syntax_aware
// Rust source line 782
/// Whether indentation of pasted content should be adjusted based on the context.
// Rust source line 783
///
// Rust source line 784
/// Default: true
// Rust source line 786
/// Task configuration for this language.
// Rust source line 787
///
// Rust source line 788
/// Default: {}
// Rust source line 790
/// Whether to pop the completions menu while typing in an editor without
// Rust source line 791
/// explicitly requesting it.
// Rust source line 792
///
// Rust source line 793
/// Default: true
// Rust source line 795
/// Whether to display inline and alongside documentation for items in the
// Rust source line 796
/// completions menu.
// Rust source line 797
///
// Rust source line 798
/// Default: true
// Rust source line 800
/// Controls how completions are processed for this language.
// Rust source line 802
/// Preferred debuggers for this language.
// Rust source line 803
///
// Rust source line 804
/// Default: []
// Rust source line 806
/// Whether to enable word diff highlighting in the editor.
// Rust source line 807
///
// Rust source line 808
/// When enabled, changed words within modified lines are highlighted
// Rust source line 809
/// to show exactly what changed.
// Rust source line 810
///
// Rust source line 811
/// Default: true
// Rust source line 813
/// Whether to use tree-sitter bracket queries to detect and colorize the brackets in the editor.
// Rust source line 814
///
// Rust source line 815
/// Default: false
// Rust source line 819
/// Controls how whitespace should be displayedin the editor.
// Rust source line 835
/// Draw whitespace only for the selected text.
// Rust source line 837
/// Do not draw any tabs or spaces.
// Rust source line 839
/// Draw all invisible symbols.
// Rust source line 841
/// Draw whitespaces at boundaries only.
// Rust source line 842
///
// Rust source line 843
/// For a whitespace to be on a boundary, any of the following conditions need to be met:
// Rust source line 844
/// - It is a tab
// Rust source line 845
/// - It is adjacent to an edge (start or end)
// Rust source line 846
/// - It is adjacent to a whitespace (left or right)
// Rust source line 848
/// Draw whitespaces only after non-whitespace characters.
// Rust source line 859
/// The behavior of `editor::Rewrap`.
// Rust source line 875
/// Only rewrap within comments.
// Rust source line 878
/// Only rewrap within the current selection(s).
// Rust source line 880
/// Allow rewrapping anywhere.
// Rust source line 887
/// Enables or disables auto-closing of JSX tags.
// Rust source line 891
/// The settings for inlay hints.
// Rust source line 895
/// Global switch to toggle hints on and off.
// Rust source line 896
///
// Rust source line 897
/// Default: false
// Rust source line 899
/// Global switch to toggle inline values on and off when debugging.
// Rust source line 900
///
// Rust source line 901
/// Default: true
// Rust source line 903
/// Whether type hints should be shown.
// Rust source line 904
///
// Rust source line 905
/// Default: true
// Rust source line 907
/// Whether parameter hints should be shown.
// Rust source line 908
///
// Rust source line 909
/// Default: true
// Rust source line 911
/// Whether other hints should be shown.
// Rust source line 912
///
// Rust source line 913
/// Default: true
// Rust source line 915
/// Whether to show a background for inlay hints.
// Rust source line 916
///
// Rust source line 917
/// If set to `true`, the background will use the `hint.background` color
// Rust source line 918
/// from the current theme.
// Rust source line 919
///
// Rust source line 920
/// Default: false
// Rust source line 922
/// Whether or not to debounce inlay hints updates after buffer edits.
// Rust source line 923
///
// Rust source line 924
/// Set to 0 to disable debouncing.
// Rust source line 925
///
// Rust source line 926
/// Default: 700
// Rust source line 928
/// Whether or not to debounce inlay hints updates after buffer scrolls.
// Rust source line 929
///
// Rust source line 930
/// Set to 0 to disable debouncing.
// Rust source line 931
///
// Rust source line 932
/// Default: 50
// Rust source line 934
/// Toggles inlay hints (hides or shows) when the user presses the modifiers specified.
// Rust source line 935
/// If only a subset of the modifiers specified is pressed, hints are not toggled.
// Rust source line 936
/// If no modifiers are specified, this is equivalent to `null`.
// Rust source line 937
///
// Rust source line 938
/// Default: null
// Rust source line 942
/// The kind of an inlay hint.
// Rust source line 945
/// An inlay hint for a type.
// Rust source line 947
/// An inlay hint for a parameter.
// Rust source line 952
/// Returns the [`InlayHintKind`]fromthe given name.
// Rust source line 953
///
// Rust source line 954
/// Returns `None` if `name` does not match any of the expected
// Rust source line 955
/// string representations.
// Rust source line 964
/// Returns the name of this [`InlayHintKind`].
// Rust source line 973
/// Controls how completions are processed for this language.
// Rust source line 978
/// Controls how words are completed.
// Rust source line 979
/// For large documents, not all words may be fetched for completion.
// Rust source line 980
///
// Rust source line 981
/// Default: `fallback`
// Rust source line 983
/// How many characters has to be in the completions query to automatically show the words-based completions.
// Rust source line 984
/// Before that value, it's still possible to trigger the words-based completion manually with the corresponding editor command.
// Rust source line 985
///
// Rust source line 986
/// Default: 3
// Rust source line 988
/// Whether to fetch LSP completions or not.
// Rust source line 989
///
// Rust source line 990
/// Default: true
// Rust source line 992
/// When fetching LSP completions, determines how long to wait for a response of a particular server.
// Rust source line 993
/// When set to 0, waits indefinitely.
// Rust source line 994
///
// Rust source line 995
/// Default: 0
// Rust source line 997
/// Controls how LSP completions are inserted.
// Rust source line 998
///
// Rust source line 999
/// Default: "replace_suffix"
// Rust source line 1018
/// Replaces text before the cursor, using the `insert` range described in the LSP specification.
// Rust source line 1020
/// Replaces text before and after the cursor, using the `replace` range described in the LSP specification.
// Rust source line 1022
/// Behaves like `"replace"` if the text that would be replaced is a subsequence of the completion text,
// Rust source line 1023
/// and like `"insert"` otherwise.
// Rust source line 1025
/// Behaves like `"replace"` if the text after the cursor is a suffix of the completion, and like
// Rust source line 1026
/// `"insert"` otherwise.
// Rust source line 1030
/// Controls how document's words are completed.
// Rust source line 1046
/// Always fetch document's words for completions along with LSP completions.
// Rust source line 1048
/// Only if LSP response errors or times out,
// Rust source line 1049
/// use document's words to show completions.
// Rust source line 1051
/// Never fetch or complete document's words for completions.
// Rust source line 1052
/// (Word-based completions can still be queried via a separate action)
// Rust source line 1056
/// Allows to enable/disable formatting with Prettier
// Rust source line 1057
/// and configure default Prettier, used when no project-level Prettier installation is found.
// Rust source line 1058
/// Prettier formatting is disabled by default.
// Rust source line 1062
/// Enables or disables formatting with Prettier for a given language.
// Rust source line 1065
/// Forces Prettier integration to use a specific parser name when formatting files with the language.
// Rust source line 1068
/// Forces Prettier integration to use specific plugins when formatting files with the language.
// Rust source line 1069
/// The default Prettier will be installed with these plugins.
// Rust source line 1072
/// Default Prettier options, in the format as in package.json section for Prettier.
// Rust source line 1073
/// If project installs Prettier via its package.json, these options will be ignored.
// Rust source line 1078
/// TODO: this should just be a bool
// Rust source line 1079
/// Controls the behavior of formatting files when they are saved.
// Rust source line 1095
/// Files should be formatted on save.
// Rust source line 1097
/// Files should not be formatted on save.
// Rust source line 1099
/// Only lines with unstaged changes are formatted on save.
// Rust source line 1100
/// Requires source control and LSP range formatting support.
// Rust source line 1101
/// If no git diff is available or if the LSP doesn't support
// Rust source line 1102
/// range formatting, formatting is skipped.
// Rust source line 1104
/// Only lines with unstaged changes are formatted on save.
// Rust source line 1105
/// If no git diff is available (e.g., when source control is
// Rust source line 1106
/// unavailable) or if the LSP doesn't support range formatting,
// Rust source line 1107
/// falls back to formatting the whole file.
// Rust source line 1111
/// Controls how line endings are normalized when a buffer is saved.
// Rust source line 1127
/// Preserve the existing line endings of the file. New files use the
// Rust source line 1128
/// platform default line ending.
// Rust source line 1131
/// Use LF for new files and files with no existing line-ending
// Rust source line 1132
/// convention, while preserving existing LF or CRLF files.
// Rust source line 1135
/// Use CRLF for new files and files with no existing line-ending
// Rust source line 1136
/// convention, while preserving existing LF or CRLF files.
// Rust source line 1139
/// Normalize line endings to LF (`\n`) during format and save.
// Rust source line 1142
/// Normalize line endings to CRLF (`\r\n`) during format and save.
// Rust source line 1147
/// Controls which formatters should be used when formatting code.
// Rust source line 1170
/// Controls which formatter should be used when formatting code. If there are multiple formatters, they are executed in the order of declaration.
// Rust source line 1174
/// Format files using Zed's Prettier integration (if applicable),
// Rust source line 1175
/// or falling back to formatting via language server.
// Rust source line 1178
/// Do not format code.
// Rust source line 1180
/// Format code using Zed's Prettier integration.
// Rust source line 1182
/// Format code using an external command.
// Rust source line 1184
/// The external program to run.
// Rust source line 1186
/// The arguments to pass to the program.
// Rust source line 1189
/// Files should be formatted using a code action executed by language servers.
// Rust source line 1191
/// Format code using a language server.
// Rust source line 1199
// allow specifying language servers as "language_server" or {"language_server": {"name": ...}}
// Rust source line 1238
/// Format code using a specific language server.
// Rust source line 1242
/// Format code using the current language server.
// Rust source line 1256
/// The name of the language server to format with
// Rust source line 1260
/// The settings for indent guides.
// Rust source line 1264
/// Whether to display indent guides in the editor.
// Rust source line 1265
///
// Rust source line 1266
/// Default: true
// Rust source line 1268
/// The width of the indent guides in pixels, between 1 and 10.
// Rust source line 1269
///
// Rust source line 1270
/// Default: 1
// Rust source line 1272
/// The width of the active indent guide in pixels, between 1 and 10.
// Rust source line 1273
///
// Rust source line 1274
/// Default: 1
// Rust source line 1276
/// Determines how indent guides are colored.
// Rust source line 1277
///
// Rust source line 1278
/// Default: Fixed
// Rust source line 1280
/// Determines how indent guide backgrounds are colored.
// Rust source line 1281
///
// Rust source line 1282
/// Default: Disabled
// Rust source line 1286
/// The task settings for a particular language.
// Rust source line 1290
/// Extra task variables to set for a particular language.
// Rust source line 1293
/// Use LSP tasks over Zed language extension ones.
// Rust source line 1294
/// If no LSP tasks are returned due to error/timeout or regular execution,
// Rust source line 1295
/// Zed language extension tasks will be used instead.
// Rust source line 1296
///
// Rust source line 1297
/// Other Zed tasks will still be shown:
// Rust source line 1298
/// * Zed task from either of the task config file
// Rust source line 1299
/// * Zed task from history (e.g. one-off task was spawned before)
// Rust source line 1303
/// Map from language name to settings.
// Rust source line 1308
/// Map from language name to file patterns.
// Rust source line 1322
/// Determines how indent guides are colored.
// Rust source line 1339
/// Do not render any lines for indent guides.
// Rust source line 1341
/// Use the same color for all indentation levels.
// Rust source line 1344
/// Use a different color for each indentation level.
// Rust source line 1348
/// Determines how indent guide backgrounds are colored.
// Rust source line 1365
/// Do not render any background for indent guides.
// Rust source line 1368
/// Use a different color for each indentation level.
