// SPDX-License-Identifier: GPL-3.0-or-later
module editoractions

// Original production comments retained by source line.
// Rust line 1
//! This module contains all actions supported by [`Editor`].
// Rust line 8
/// Selects the next occurrence of the current selection.
// Rust line 17
/// Selects the previous occurrence of the current selection.
// Rust line 26
/// Moves the cursor to the beginning of the current line.
// Rust line 37
/// Selects from the cursor to the beginning of the current line.
// Rust line 48
/// Deletes from the cursor to the beginning of the current line.
// Rust line 57
/// Moves the cursor up by one page.
// Rust line 66
/// Moves the cursor down by one page.
// Rust line 75
/// Moves the cursor to the end of the current line.
// Rust line 84
/// Selects from the cursor to the end of the current line.
// Rust line 93
/// Toggles the display of available code actions at the cursor position.
// Rust line 98
// Source from which the action was deployed.
// Rust line 102
// Run first available task if there is only one.
// Rust line 115
/// Confirms and accepts the currently selected completion suggestion.
// Rust line 124
/// Composes multiple completion suggestions into a single completion.
// Rust line 133
/// Confirms and applies the currently selected code action.
// Rust line 142
/// Toggles comment markers for the selected lines.
// Rust line 151
/// Whether to add comment markers to blank lines inside a multi-line
// Rust line 152
/// selection. A line of only whitespace counts as blank. Defaults to true.
// Rust line 157
// `Default` is written out rather than derived because `comment_empty_lines`
// Rust line 158
// defaults to true.
// Rust line 169
/// Toggles block comment markers for the selected text.
// Rust line 175
/// Moves the cursor up by a specified number of lines.
// Rust line 184
/// Moves the cursor down by a specified number of lines.
// Rust line 193
/// Extends selection up by a specified number of lines.
// Rust line 202
/// Extends selection down by a specified number of lines.
// Rust line 211
/// Expands all excerpts with selections.
// Rust line 220
/// Expands excerpts above the current position.
// Rust line 229
/// Expands excerpts below the current position.
// Rust line 238
/// Handles text input in the editor.
// Rust line 243
/// Deletes from the cursor to the end of the next word.
// Rust line 244
/// Stops before the end of the next word, if whitespace sequences of length >= 2 are encountered.
// Rust line 251
// Whether to stop before the end of the next word, if language-defined bracket is encountered.
// Rust line 256
/// Deletes from the cursor to the start of the previous word.
// Rust line 257
/// Stops before the start of the previous word, if whitespace sequences of length >= 2 are encountered.
// Rust line 264
// Whether to stop before the start of the previous word, if language-defined bracket is encountered.
// Rust line 269
/// Deletes from the cursor to the end of the next subword.
// Rust line 270
/// Stops before the end of the next subword, if whitespace sequences of length >= 2 are encountered.
// Rust line 277
// Whether to stop before the start of the previous word, if language-defined bracket is encountered.
// Rust line 282
/// Deletes from the cursor to the start of the previous subword.
// Rust line 283
/// Stops before the start of the previous subword, if whitespace sequences of length >= 2 are encountered.
// Rust line 290
// Whether to stop before the start of the previous word, if language-defined bracket is encountered.
// Rust line 295
/// Cuts from cursor to end of line.
// Rust line 304
/// Folds all code blocks at the specified indentation level.
// Rust line 309
/// Spawns the nearest available task from the current cursor position.
// Rust line 332
/// Splits selection into individual lines.
// Rust line 337
/// Keep the text selected after splitting instead of collapsing to cursors.
// Rust line 342
/// Expands the diagnostic under the cursor, if any, in case diagnostics are not
// Rust line 343
/// yet active. Otherwise, goes to the next diagnostic in the file.
// Rust line 352
/// Expands the diagnostic under the cursor, if any, in case diagnostics are not
// Rust line 353
/// yet active. Otherwise, goes to the previous diagnostic in the file.
// Rust line 362
/// Adds a cursor above the current selection.
// Rust line 371
/// Adds a cursor below the current selection.
// Rust line 380
/// Inserts a snippet at the cursor.
// Rust line 385
/// Language name if using a named snippet, or `None` for a global snippet
// Rust line 386
///
// Rust line 387
/// This is typically lowercase and matches the filename containing the snippet, without the `.json` extension.
// Rust line 389
/// Name if using a named snippet
// Rust line 392
/// Snippet body, if not using a named snippet
// Rust line 393
// todo(andrew): use `ListOrDirect` or similar for multiline snippet body
// Rust line 400
/// Runs program execution to the current cursor position.
// Rust line 402
/// Evaluates the selected text in the debugger context.
// Rust line 410
/// Toggles the go to line dialog.
// Rust line 419
/// Toggles a block quote (`> `) prefix on the selected lines (or the
// Rust line 420
/// current line) while in Markdown files.
// Rust line 428
/// Accepts the full edit prediction.
// Rust line 430
/// Amends the editor text with hint's edit (if sent).
// Rust line 432
/// Accepts a partial edit prediction.
// Rust line 436
/// Applies all diff hunks in the editor.
// Rust line 438
/// Applies the diff hunk at the current position.
// Rust line 440
/// Deletes the character before the cursor.
// Rust line 442
/// Shows git blame information for the current line.
// Rust line 444
/// Cancels the current operation.
// Rust line 446
/// Cancels the running flycheck operation.
// Rust line 448
/// Cancels pending language server work.
// Rust line 450
/// Clears flycheck results.
// Rust line 452
/// Confirms the rename operation.
// Rust line 454
/// Confirms completion by inserting at cursor.
// Rust line 456
/// Confirms completion by replacing existing text.
// Rust line 458
/// Navigates to the first item in the context menu.
// Rust line 460
/// Navigates to the last item in the context menu.
// Rust line 462
/// Navigates to the next item in the context menu.
// Rust line 464
/// Navigates to the previous item in the context menu.
// Rust line 466
/// Converts indentation from tabs to spaces.
// Rust line 468
/// Converts indentation from spaces to tabs.
// Rust line 470
/// Converts selected text to kebab-case.
// Rust line 472
/// Converts selected text to lowerCamelCase.
// Rust line 474
/// Converts selected text to lowercase.
// Rust line 476
/// Toggles the case of selected text.
// Rust line 478
/// Converts selected text to sentence case.
// Rust line 480
/// Converts selected text to snake_case.
// Rust line 482
/// Converts selected text to Title Case.
// Rust line 484
/// Converts selected text to UpperCamelCase.
// Rust line 486
/// Converts selected text to UPPERCASE.
// Rust line 488
/// Applies ROT13 cipher to selected text.
// Rust line 490
/// Applies ROT47 cipher to selected text.
// Rust line 492
/// Base64-encodes the selected text or word under cursor.
// Rust line 494
/// Base64-decodes the selected text or word under cursor.
// Rust line 496
/// Copies selected text to the clipboard.
// Rust line 498
/// Copies selected text to the clipboard with leading/trailing whitespace trimmed.
// Rust line 500
/// Copies the current file location to the clipboard.
// Rust line 502
/// Copies the highlighted text as JSON.
// Rust line 504
/// Copies the current file name to the clipboard.
// Rust line 506
/// Copies the file name without extension to the clipboard.
// Rust line 508
/// Copies a permalink to the current line or selection.
// Rust line 510
/// Cuts selected text to the clipboard.
// Rust line 512
/// Deletes the character after the cursor.
// Rust line 514
/// Deletes the current line.
// Rust line 516
/// Deletes from cursor to end of line.
// Rust line 518
/// Diffs the text stored in the clipboard against the current selection.
// Rust line 520
/// Displays names of all active cursors.
// Rust line 522
/// Duplicates the current line below.
// Rust line 524
/// Duplicates the current line above.
// Rust line 526
/// Duplicates the current selection.
// Rust line 528
/// Expands all diff hunks in the editor.
// Rust line 531
/// Collapses all diff hunks in the editor.
// Rust line 533
/// Toggles all diff hunks in the editor. Collapses all hunks if any are
// Rust line 534
/// currently expanded, otherwise expands all hunks.
// Rust line 536
/// Expands macros recursively at cursor position.
// Rust line 538
/// Finds the next match in the search.
// Rust line 540
/// Finds the previous match in the search.
// Rust line 542
/// Folds the current code block.
// Rust line 544
/// Folds all foldable regions in the editor.
// Rust line 546
/// Folds all code blocks at indentation level 1.
// Rust line 549
/// Folds all code blocks at indentation level 2.
// Rust line 552
/// Folds all code blocks at indentation level 3.
// Rust line 555
/// Folds all code blocks at indentation level 4.
// Rust line 558
/// Folds all code blocks at indentation level 5.
// Rust line 561
/// Folds all code blocks at indentation level 6.
// Rust line 564
/// Folds all code blocks at indentation level 7.
// Rust line 567
/// Folds all code blocks at indentation level 8.
// Rust line 570
/// Folds all code blocks at indentation level 9.
// Rust line 573
/// Folds all code blocks at the same indentation level of the current
// Rust line 574
/// line.
// Rust line 576
/// Folds all function bodies in the editor.
// Rust line 578
/// Folds the current code block and all its children.
// Rust line 580
/// Folds the selected ranges.
// Rust line 582
/// Toggles focus back to the last active buffer.
// Rust line 584
/// Toggles folding at the current position.
// Rust line 586
/// Toggles recursive folding at the current position.
// Rust line 588
/// Toggles all folds in a buffer or all excerpts in multibuffer.
// Rust line 590
/// Formats the entire document.
// Rust line 592
/// Formats only the selected text.
// Rust line 593
///
// Rust line 594
/// This action is only available when the active formatter can format ranges.
// Rust line 595
/// When using a language server, this sends an LSP range formatting request for each
// Rust line 596
/// selection, and is hidden when the selected buffer's configured language server does
// Rust line 597
/// not advertise range-formatting support. When using Prettier, Prettier's own range
// Rust line 598
/// formatting is used to format the encompassing range of all selections, and resulting
// Rust line 599
/// edits outside the selected ranges are discarded. External command formatters do not
// Rust line 600
/// support range formatting and are skipped.
// Rust line 602
/// Goes to declaration in a split pane.
// Rust line 604
/// Goes to definition in a split pane.
// Rust line 606
/// Goes to the next diff hunk.
// Rust line 608
/// Goes to the previous diff hunk.
// Rust line 610
/// Goes to implementation in a split pane.
// Rust line 612
/// Goes to the next bookmark in the file.
// Rust line 614
/// Goes to the next change in the file.
// Rust line 616
/// Goes to the parent module of the current file.
// Rust line 618
/// Goes to the previous bookmark in the file.
// Rust line 620
/// Goes to the previous change in the file.
// Rust line 622
/// Goes to the next symbol.
// Rust line 624
/// Goes to the previous symbol.
// Rust line 626
/// Goes to the next reference to the symbol under the cursor.
// Rust line 628
/// Goes to the previous reference to the symbol under the cursor.
// Rust line 630
/// Goes to type definition in a split pane.
// Rust line 632
/// Goes to the next document highlight.
// Rust line 634
/// Goes to the previous document highlight.
// Rust line 636
/// Scrolls down by half a page.
// Rust line 638
/// Scrolls up by half a page.
// Rust line 640
/// Shows hover information for the symbol at cursor.
// Rust line 642
/// Expands the selected debugger hover entry.
// Rust line 644
/// Collapses the selected debugger hover entry.
// Rust line 646
/// Selects the next debugger hover entry.
// Rust line 648
/// Selects the previous debugger hover entry.
// Rust line 650
/// Increases indentation of selected lines.
// Rust line 652
/// Inserts a UUID v4 at cursor position.
// Rust line 654
/// Inserts a UUID v7 at cursor position.
// Rust line 656
/// Joins the current line with the next line.
// Rust line 658
/// Cuts to kill ring (Emacs-style).
// Rust line 660
/// Yanks from kill ring (Emacs-style).
// Rust line 662
/// Moves cursor down one line.
// Rust line 664
/// Moves cursor up one line.
// Rust line 666
/// Moves cursor left.
// Rust line 668
/// Moves the current line down.
// Rust line 670
/// Moves the current line up.
// Rust line 672
/// Moves cursor right.
// Rust line 674
/// Moves cursor to the beginning of the document.
// Rust line 676
/// Moves cursor to the enclosing bracket.
// Rust line 678
/// Selects the content within the nearest enclosing delimiters
// Rust line 679
/// (brackets, braces, parentheses, or quotes), excluding the
// Rust line 680
/// delimiters.
// Rust line 681
/// Repeating the action expands the selection to the next enclosing
// Rust line 682
/// pair.
// Rust line 684
/// Selects the nearest enclosing delimiters (brackets, braces,
// Rust line 685
/// parentheses, or quotes) together with the content between them.
// Rust line 686
/// Repeating the action expands the selection to the next enclosing
// Rust line 687
/// pair.
// Rust line 689
/// Moves cursor to the end of the document.
// Rust line 691
/// Moves cursor to the end of the paragraph.
// Rust line 693
/// Moves cursor to the start of the next comment paragraph.
// Rust line 695
/// Moves cursor to the end of the next subword.
// Rust line 697
/// Moves cursor to the end of the next word.
// Rust line 699
/// Moves cursor to the start of the previous comment paragraph.
// Rust line 701
/// Moves cursor to the start of the previous subword.
// Rust line 703
/// Moves cursor to the start of the previous word.
// Rust line 705
/// Moves cursor to the start of the paragraph.
// Rust line 707
/// Moves cursor to the start of the current excerpt.
// Rust line 709
/// Moves cursor to the start of the next excerpt.
// Rust line 711
/// Moves cursor to the end of the current excerpt.
// Rust line 713
/// Moves cursor to the end of the previous excerpt.
// Rust line 715
/// Moves cursor to the start of the next larger syntax node.
// Rust line 717
/// Moves cursor to the end of the next larger syntax node.
// Rust line 719
/// Inserts a new line and moves cursor to it.
// Rust line 721
/// Inserts a new line above the current line.
// Rust line 723
/// Inserts a new line below the current line.
// Rust line 725
/// Navigates to the next edit prediction.
// Rust line 727
/// Scrolls to the next screen.
// Rust line 729
/// Goes to the next snippet tabstop if one exists.
// Rust line 731
/// Opens a view of all bookmarks in the project.
// Rust line 733
/// Opens the context menu at cursor position.
// Rust line 735
/// Opens excerpts from the current file.
// Rust line 737
/// Opens excerpts in a split pane.
// Rust line 739
/// Opens the proposed changes editor.
// Rust line 741
/// Opens documentation for the symbol at cursor.
// Rust line 743
/// Opens a permalink to the current line or selection.
// Rust line 745
/// Opens the file whose name is selected in the editor.
// Rust line 748
/// Opens all selections in a multibuffer.
// Rust line 750
/// Opens the URL at cursor position.
// Rust line 752
/// Organizes import statements.
// Rust line 754
/// Decreases indentation of selected lines.
// Rust line 756
/// Automatically adjusts indentation based on context.
// Rust line 758
/// Scrolls down by one page.
// Rust line 760
/// Scrolls up by one page.
// Rust line 762
/// Pastes from clipboard.
// Rust line 764
/// Navigates to the previous edit prediction.
// Rust line 766
/// Goes to the previous snippet tabstop if one exists.
// Rust line 768
/// Redoes the last undone edit.
// Rust line 770
/// Redoes the last selection change.
// Rust line 772
/// Renames the symbol at cursor.
// Rust line 774
/// Restarts the language server for the current file.
// Rust line 776
/// Reverses the order of selected lines.
// Rust line 778
/// Reloads the file from disk.
// Rust line 780
/// Rewraps text to fit within the preferred line length.
// Rust line 782
/// Rotates selections or lines backward.
// Rust line 784
/// Rotates selections or lines forward.
// Rust line 786
/// Runs flycheck diagnostics.
// Rust line 788
/// Scrolls the cursor to the bottom of the viewport.
// Rust line 790
/// Scrolls the cursor to the center of the viewport.
// Rust line 792
/// Cycles cursor position between center, top, and bottom.
// Rust line 794
/// Scrolls the cursor to the top of the viewport.
// Rust line 796
/// Selects all text in the editor.
// Rust line 798
/// Selects all matches of the current selection.
// Rust line 800
/// Selects to the start of the current excerpt.
// Rust line 802
/// Selects to the start of the next excerpt.
// Rust line 804
/// Selects to the end of the current excerpt.
// Rust line 806
/// Selects to the end of the previous excerpt.
// Rust line 808
/// Extends selection down.
// Rust line 810
/// Selects the enclosing symbol.
// Rust line 812
/// Selects to the start of the next larger syntax node.
// Rust line 814
/// Selects to the end of the next larger syntax node.
// Rust line 816
/// Selects the next larger syntax node.
// Rust line 818
/// Selects the next syntax node sibling.
// Rust line 820
/// Selects the previous syntax node sibling.
// Rust line 822
/// Extends selection left.
// Rust line 824
/// Selects the current line.
// Rust line 826
/// Extends selection down by one page.
// Rust line 828
/// Extends selection up by one page.
// Rust line 830
/// Extends selection right.
// Rust line 832
/// Selects the next smaller syntax node.
// Rust line 834
/// Selects to the beginning of the document.
// Rust line 836
/// Selects to the end of the document.
// Rust line 838
/// Selects to the end of the paragraph.
// Rust line 840
/// Selects to the end of the next subword.
// Rust line 842
/// Selects to the end of the next word.
// Rust line 844
/// Selects to the start of the previous subword.
// Rust line 846
/// Selects to the start of the previous word.
// Rust line 848
/// Selects to the start of the paragraph.
// Rust line 850
/// Extends selection up.
// Rust line 852
/// Shows code completion suggestions at the cursor position.
// Rust line 854
/// Shows the system character palette.
// Rust line 856
/// Shows edit prediction at cursor.
// Rust line 858
/// Shows signature help for the current function.
// Rust line 860
/// Shows word completions.
// Rust line 862
/// Randomly shuffles selected lines.
// Rust line 864
/// Navigates to the next signature in the signature help popup.
// Rust line 866
/// Navigates to the previous signature in the signature help popup.
// Rust line 868
/// Sorts selected lines by length.
// Rust line 870
/// Sorts selected lines case-insensitively.
// Rust line 872
/// Sorts selected lines case-sensitively.
// Rust line 874
/// Stops the language server for the current file.
// Rust line 876
/// Switches between source and header files.
// Rust line 878
/// Inserts a tab character or indents.
// Rust line 880
/// Removes a tab character or outdents.
// Rust line 882
/// Toggles a bookmark at the current line.
// Rust line 884
/// Toggles a bookmark at the current line, prompting for a label when adding one.
// Rust line 886
/// Edits the bookmark's label at the current line.
// Rust line 888
/// Toggles a breakpoint at the current line.
// Rust line 890
/// Toggles the case of selected text.
// Rust line 892
/// Disables the breakpoint at the current line.
// Rust line 894
/// Enables the breakpoint at the current line.
// Rust line 896
/// Edits the log message for a breakpoint.
// Rust line 898
/// Toggles automatic signature help.
// Rust line 900
/// Toggles inline git blame display.
// Rust line 902
/// Opens the git commit for the blame at cursor.
// Rust line 904
/// Opens a blame of the file at the revision of the blame entry at cursor.
// Rust line 906
/// Opens a blame of the file at the revision preceding the blame entry at cursor.
// Rust line 908
/// Toggles the diagnostics panel.
// Rust line 910
/// Toggles indent guides display.
// Rust line 912
/// Toggles inlay hints display.
// Rust line 914
/// Toggles code lens display.
// Rust line 916
/// Toggles semantic highlights display.
// Rust line 918
/// Toggles inline values display.
// Rust line 920
/// Toggles inline diagnostics display.
// Rust line 922
/// Toggles edit prediction feature.
// Rust line 924
/// Toggles line numbers display.
// Rust line 926
/// Toggles the minimap display.
// Rust line 928
/// Swaps the start and end of the current selection.
// Rust line 930
/// Sets a mark at the current position.
// Rust line 932
/// Toggles relative line numbers display.
// Rust line 934
/// Toggles diff display for selected hunks.
// Rust line 937
/// Stores the diff review comment locally (for later batch submission).
// Rust line 939
/// Toggles the expanded state of the comments section in the overlay.
// Rust line 941
/// Sends all stored review comments to the Agent panel.
// Rust line 943
/// Toggles the selection menu.
// Rust line 945
/// Toggles soft wrap mode.
// Rust line 947
/// Toggles the tab bar display.
// Rust line 949
/// Transposes characters around cursor.
// Rust line 951
/// Undoes the last edit.
// Rust line 953
/// Undoes the last selection change.
// Rust line 955
/// Unfolds all folded regions.
// Rust line 957
/// Unfolds lines at cursor.
// Rust line 959
/// Unfolds recursively at cursor.
// Rust line 961
/// Removes duplicate lines (case-insensitive).
// Rust line 963
/// Removes duplicate lines (case-sensitive).
// Rust line 965
/// Removes the surrounding syntax node (for example brackets, or closures)
// Rust line 966
/// from the current selections.
// Rust line 968
/// Wraps selections in tag specified by language.
// Rust line 970
/// Wraps selections in an expanded Emmet abbreviation.
// Rust line 972
/// Aligns selections from different rows into the same column
// Rust line 974
/// Saves the current location to navigation history.
// Rust line 976
/// Toggles breadcrumbs display.
// Rust line 981
/// Goes to the definition of the symbol at cursor.
// Rust line 986
/// Where to show the definitions. Falls back to the `lsp_results_location`
// Rust line 987
/// setting when omitted. A single result is always opened directly.
// Rust line 992
/// Goes to the declaration of the symbol at cursor.
// Rust line 997
/// Where to show the declarations. Falls back to the `lsp_results_location`
// Rust line 998
/// setting when omitted. A single result is always opened directly.
// Rust line 1003
/// Goes to the implementation of the symbol at cursor.
// Rust line 1008
/// Where to show the implementations. Falls back to the `lsp_results_location`
// Rust line 1009
/// setting when omitted. A single result is always opened directly.
// Rust line 1014
/// Goes to the type definition of the symbol at cursor.
// Rust line 1019
/// Where to show the definitions. Falls back to the `lsp_results_location`
// Rust line 1020
/// setting when omitted. A single result is always opened directly.
// Rust line 1025
/// Finds all references to the symbol at cursor.
// Rust line 1032
/// Where to show the references. Falls back to the `lsp_results_location`
// Rust line 1033
/// setting when omitted. A single result is always opened directly.
// Rust line 1047
/// Edits a stored review comment inline.
// Rust line 1055
/// Deletes a stored review comment.
// Rust line 1063
/// Confirms an inline edit of a review comment.
// Rust line 1071
/// Cancels an inline edit of a review comment.
