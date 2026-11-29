// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

// Exact upstream source-prefix comments, indexed independently of V formatting.
// Source-local logic and adapted explanations live in the corresponding V files.
// Comments inside excluded test helpers remain here to preserve the full prefix.

// buffer.rs:L82:C001
// /// Indicate whether a [`Buffer`] has permissions to edit.

// buffer.rs:L85:C002
// /// The buffer is a mutable replica.

// buffer.rs:L87:C003
// /// The buffer is a mutable replica, but toggled to be only readable.

// buffer.rs:L89:C004
// /// The buffer is a read-only replica.

// buffer.rs:L94:C005
// /// Returns `true` if the capability is `ReadWrite`.

// buffer.rs:L102:C006
// /// An in-memory representation of a source code file, including its text,

// buffer.rs:L103:C007
// /// syntax trees, git status, and diagnostics.

// buffer.rs:L107:C008
// /// Filesystem state, `None` when there is no path.

// buffer.rs:L109:C009
// /// The mtime of the file when this buffer was last loaded from

// buffer.rs:L110:C010
// /// or saved to disk.

// buffer.rs:L112:C011
// /// The version vector when this buffer was last loaded from

// buffer.rs:L113:C012
// /// or saved to disk.

// buffer.rs:L138:C013
// /// Memoize calls to has_changes_since(saved_version).

// buffer.rs:L139:C014
// /// The contents of a cell are (self.version, has_changes) at the time of a last call.

// buffer.rs:L193:C015
// /// An immutable, cheaply cloneable representation of a fixed

// buffer.rs:L194:C016
// /// state of a buffer.

// buffer.rs:L209:C017
// /// The kind and amount of indentation in a particular line. For now,

// buffer.rs:L210:C018
// /// assumes that indentation is all the same character.

// buffer.rs:L213:C019
// /// The number of bytes that comprise the indentation.

// buffer.rs:L215:C020
// /// The kind of whitespace used for indentation.

// buffer.rs:L219:C021
// /// A whitespace character that's used for indentation.

// buffer.rs:L222:C022
// /// An ASCII space character.

// buffer.rs:L225:C023
// /// An ASCII tab character.

// buffer.rs:L229:C024
// /// The shape of a selection cursor.

// buffer.rs:L232:C025
// /// A vertical bar

// buffer.rs:L235:C026
// /// A block that surrounds the following character

// buffer.rs:L237:C027
// /// An underline that runs along the following character

// buffer.rs:L239:C028
// /// A box drawn around the following character

// buffer.rs:L262:C029
// /// An operation used to synchronize this buffer with its other replicas.

// buffer.rs:L265:C030
// /// A text operation.

// buffer.rs:L268:C031
// /// An update to the buffer's diagnostics.

// buffer.rs:L270:C032
// /// The id of the language server that produced the new diagnostics.

// buffer.rs:L272:C033
// /// The diagnostics.

// buffer.rs:L274:C034
// /// The buffer's lamport timestamp.

// buffer.rs:L278:C035
// /// An update to the most recent selections in this buffer.

// buffer.rs:L280:C036
// /// The selections.

// buffer.rs:L282:C037
// /// The buffer's lamport timestamp.

// buffer.rs:L284:C038
// /// Whether the selections are in 'line mode'.

// buffer.rs:L286:C039
// /// The [`CursorShape`] associated with these selections.

// buffer.rs:L290:C040
// /// An update to the characters that should trigger autocompletion

// buffer.rs:L291:C041
// /// for this buffer.

// buffer.rs:L293:C042
// /// The characters that trigger autocompletion.

// buffer.rs:L295:C043
// /// The buffer's lamport timestamp.

// buffer.rs:L297:C044
// /// The language server ID.

// buffer.rs:L301:C045
// /// An update to the line ending type of this buffer.

// buffer.rs:L303:C046
// /// The line ending type.

// buffer.rs:L305:C047
// /// The buffer's lamport timestamp.

// buffer.rs:L323:C048
// /// An event that occurs in a buffer.

// buffer.rs:L326:C049
// /// The buffer was changed in a way that must be

// buffer.rs:L327:C050
// /// propagated to its other replicas.

// buffer.rs:L332:C051
// /// The buffer was edited.

// buffer.rs:L334:C052
// /// The buffer's `dirty` bit changed.

// buffer.rs:L336:C053
// /// The buffer was saved.

// buffer.rs:L338:C054
// /// The buffer's file was changed on disk.

// buffer.rs:L340:C055
// /// The buffer was reloaded.

// buffer.rs:L342:C056
// /// The buffer is in need of a reload

// buffer.rs:L344:C057
// /// The buffer's language was changed.

// buffer.rs:L345:C058
// /// The boolean indicates whether this buffer did not have a language before, but does now.

// buffer.rs:L347:C059
// /// The buffer's syntax trees were updated.

// buffer.rs:L349:C060
// /// The buffer's resolved language settings were changed.

// buffer.rs:L351:C061
// /// The buffer's diagnostics were updated.

// buffer.rs:L353:C062
// /// The buffer gained or lost editing capabilities.

// buffer.rs:L357:C063
// /// The file associated with a buffer.

// buffer.rs:L359:C064
// /// Returns the [`LocalFile`] associated with this file, if the

// buffer.rs:L360:C065
// /// file is local.

// buffer.rs:L363:C066
// /// Returns whether this file is local.

// buffer.rs:L368:C067
// /// Returns whether the file is new, exists in storage, or has been deleted. Includes metadata

// buffer.rs:L369:C068
// /// only available in some states, such as modification time.

// buffer.rs:L372:C069
// /// Returns the path of this file relative to the worktree's root directory.

// buffer.rs:L375:C070
// /// Returns the path of this file relative to the worktree's parent directory (this means it

// buffer.rs:L376:C071
// /// includes the name of the worktree's root folder).

// buffer.rs:L379:C072
// /// Returns the absolute path to this file in its backing file system.

// buffer.rs:L380:C073
// /// For remote files, this is an absolute path on the remote host.

// buffer.rs:L385:C074
// /// Returns the path style of this file.

// buffer.rs:L388:C075
// /// Returns the last component of this handle's absolute path. If this handle refers to the root

// buffer.rs:L389:C076
// /// of its worktree, then this method will return the name of the worktree itself.

// buffer.rs:L392:C077
// /// Returns the id of the worktree to which this file belongs.

// buffer.rs:L393:C078
// ///

// buffer.rs:L394:C079
// /// This is needed for looking up project-specific settings.

// buffer.rs:L397:C080
// /// Converts this file into a protobuf message.

// buffer.rs:L400:C081
// /// Return whether Zed considers this to be a private file.

// buffer.rs:L408:C082
// /// The file's storage status - whether it's stored (`Present`), and if so when it was last

// buffer.rs:L409:C083
// /// modified. In the case where the file is not stored, it can be either `New` or `Deleted`. In the

// buffer.rs:L410:C084
// /// UI these two states are distinguished. For example, the buffer tab does not display a deletion

// buffer.rs:L411:C085
// /// indicator for new files.

// buffer.rs:L414:C086
// /// File created in Zed that has not been saved.

// buffer.rs:L416:C087
// /// File present on the filesystem.

// buffer.rs:L418:C088
// /// Deleted file that was previously present.

// buffer.rs:L420:C089
// /// An old version of a file that was previously present

// buffer.rs:L421:C090
// /// usually from a version control system. e.g. A git blob

// buffer.rs:L426:C091
// /// Returns the file's last known modification time on disk.

// buffer.rs:L436:C092
// /// Returns the file's size on disk in bytes.

// buffer.rs:L455:C093
// /// Returns true if this state represents a deleted file.

// buffer.rs:L465:C094
// /// The file associated with a buffer, in the case where the file is on the local disk.

// buffer.rs:L467:C095
// /// Returns the absolute path of this file

// buffer.rs:L470:C096
// /// Loads the file contents from disk and returns them as a UTF-8 encoded string.

// buffer.rs:L473:C097
// /// Loads the file's contents from disk.

// buffer.rs:L477:C098
// /// The auto-indent behavior associated with an editing operation.

// buffer.rs:L478:C099
// /// For some editing operations, each affected line of text has its

// buffer.rs:L479:C100
// /// indentation recomputed. For other operations, the entire block

// buffer.rs:L480:C101
// /// of edited text is adjusted uniformly.

// buffer.rs:L483:C102
// /// Indent each line of inserted text.

// buffer.rs:L485:C103
// /// Autoindent multiline edits, but only apply syntax-triggered outdents to single-line edits.

// buffer.rs:L487:C104
// /// Apply the same indentation adjustment to all of the lines

// buffer.rs:L488:C105
// /// in a given insertion.

// buffer.rs:L490:C106
// /// The original indentation column of the first line of each

// buffer.rs:L491:C107
// /// insertion, if it has been copied.

// buffer.rs:L492:C108
// ///

// buffer.rs:L493:C109
// /// Knowing this makes it possible to preserve the relative indentation

// buffer.rs:L494:C110
// /// of every line in the insertion from when it was copied.

// buffer.rs:L495:C111
// ///

// buffer.rs:L496:C112
// /// If the original indent column is `a`, and the first line of insertion

// buffer.rs:L497:C113
// /// is then auto-indented to column `b`, then every other line of

// buffer.rs:L498:C114
// /// the insertion will be auto-indented to column `b - a`

// buffer.rs:L513:C115
// /// A range of the buffer whose indentation should be adjusted.

// buffer.rs:L515:C116
// /// The row of the edit start in the buffer before the edit was applied.

// buffer.rs:L516:C117
// /// This is stored here because the anchor in range is created after

// buffer.rs:L517:C118
// /// the edit, so it cannot be used with the before_edit snapshot.

// buffer.rs:L546:C119
// /// An iterator that yields chunks of a buffer's text, along with their

// buffer.rs:L547:C120
// /// syntax highlights and diagnostic status.

// buffer.rs:L563:C121
// /// A chunk of a buffer's text, along with its syntax highlight and

// buffer.rs:L564:C122
// /// diagnostic status.

// buffer.rs:L567:C123
// /// The text of the chunk.

// buffer.rs:L569:C124
// /// The syntax highlighting style of the chunk.

// buffer.rs:L571:C125
// /// The highlight style that has been applied to this chunk in

// buffer.rs:L572:C126
// /// the editor.

// buffer.rs:L574:C127
// /// The severity of diagnostic associated with this chunk, if any.

// buffer.rs:L576:C128
// /// A bitset of which characters are tabs in this string.

// buffer.rs:L578:C129
// /// Bitmap of character indices in this chunk

// buffer.rs:L580:C130
// /// Bitmap of newline indices in this chunk

// buffer.rs:L582:C131
// /// Whether this chunk of text is marked as unnecessary.

// buffer.rs:L584:C132
// /// Whether this chunk of text was originally a tab character.

// buffer.rs:L586:C133
// /// Whether this chunk of text was originally an inlay.

// buffer.rs:L588:C134
// /// Whether to underline the corresponding text range in the editor.

// buffer.rs:L592:C135
// /// A set of edits to a given version of a buffer, computed asynchronously.

// buffer.rs:L609:C136
// /// A class of characters, used for characterizing a run of text.

// buffer.rs:L612:C137
// /// Whitespace.

// buffer.rs:L614:C138
// /// Punctuation.

// buffer.rs:L616:C139
// /// Word.

// buffer.rs:L620:C140
// /// Context for character classification within a specific scope.

// buffer.rs:L623:C141
// /// Character classification for completion queries.

// buffer.rs:L624:C142
// ///

// buffer.rs:L625:C143
// /// This context treats certain characters as word constituents that would

// buffer.rs:L626:C144
// /// normally be considered punctuation, such as '-' in Tailwind classes

// buffer.rs:L627:C145
// /// ("bg-yellow-100") or '.' in import paths ("foo.ts").

// buffer.rs:L629:C146
// /// Character classification for linked edits.

// buffer.rs:L630:C147
// ///

// buffer.rs:L631:C148
// /// This context handles characters that should be treated as part of

// buffer.rs:L632:C149
// /// identifiers during linked editing operations, such as '.' in JSX

// buffer.rs:L633:C150
// /// component names like `<Animated.View>`.

// buffer.rs:L637:C151
// /// A runnable is a set of data about a region that could be resolved into a task

// buffer.rs:L662:C152
// /// Returns the first line without leading whitespace unless highlighted

// buffer.rs:L663:C153
// /// and a boolean indicating if there are more lines after

// buffer.rs:L668:C154
// // Trim leading whitespace, unless an edit starts prior to it.

// buffer.rs:L707:C155
// /// Append a displayable value to the text, highlighting its range with

// buffer.rs:L708:C156
// /// `style`.

// buffer.rs:L718:C157
// /// Append a displayable value to the text without any highlighting.

// buffer.rs:L957:C158
// // Ensure that the first line of the first edit and the last line of the last edit are always fully visible

// buffer.rs:L965:C159
// /// Which pre-existing line to exclude from auto-indentation when inserting

// buffer.rs:L966:C160
// /// text.

// buffer.rs:L969:C161
// /// Exclude the preceding line when the inserted text starts with a newline.

// buffer.rs:L971:C162
// /// Exclude the following line when the inserted text ends with a newline.

// buffer.rs:L976:C163
// /// Create a new buffer with the given base text.

// buffer.rs:L990:C164
// /// Create a new buffer with the given base text that has proper line endings and other normalization applied.

// buffer.rs:L1009:C165
// /// Create a new buffer that is a replica of a remote buffer.

// buffer.rs:L1025:C166
// /// Create a new buffer that is a replica of a remote buffer, populating its

// buffer.rs:L1026:C167
// /// state from the given protobuf message.

// buffer.rs:L1047:C168
// /// Serialize the buffer's state to a protobuf message.

// buffer.rs:L1059:C169
// /// Serialize as protobufs all of the changes to the buffer since the given version.

// buffer.rs:L1109:C170
// /// Assign a language to the buffer, returning the buffer.

// buffer.rs:L1115:C171
// /// Assign a language to the buffer, blocking for up to 1ms to reparse the buffer, returning the buffer.

// buffer.rs:L1122:C172
// /// Returns the [`Capability`] of this buffer.

// buffer.rs:L1127:C173
// /// Whether this buffer can only be read.

// buffer.rs:L1132:C174
// /// Builds a [`Buffer`] with the given underlying [`TextBuffer`], diff base, [`File`] and [`Capability`].

// buffer.rs:L1249:C175
// /// Retrieve a snapshot of the buffer's current state. This is computationally

// buffer.rs:L1250:C176
// /// cheap, and allows reading from the buffer on a background thread.

// buffer.rs:L1300:C177
// // Reparse the branch buffer so that we get syntax highlighting immediately.

// buffer.rs:L1346:C178
// /// Applies all of the changes in this buffer that intersect any of the

// buffer.rs:L1347:C179
// /// given `ranges` to its base buffer.

// buffer.rs:L1348:C180
// ///

// buffer.rs:L1349:C181
// /// If `ranges` is empty, then all changes will be applied. This buffer must

// buffer.rs:L1350:C182
// /// be a branch buffer to call this method.

// buffer.rs:L1388:C183
// // cx.emit(BufferEvent::DiffBaseChanged);

// buffer.rs:L1437:C184
// /// Retrieve a snapshot of the buffer's raw text, without any

// buffer.rs:L1438:C185
// /// language-related state like the syntax tree or diagnostics.

// buffer.rs:L1441:C186
// // todo lw

// buffer.rs:L1445:C187
// /// The file associated with the buffer, if any.

// buffer.rs:L1450:C188
// /// The version of the buffer that was last saved or reloaded from disk.

// buffer.rs:L1455:C189
// /// The mtime of the buffer's file when the buffer was last saved or reloaded from disk.

// buffer.rs:L1460:C190
// /// Returns the character encoding of the buffer's file.

// buffer.rs:L1465:C191
// /// Sets the character encoding of the buffer.

// buffer.rs:L1470:C192
// /// Returns whether the buffer has a Byte Order Mark.

// buffer.rs:L1475:C193
// /// Sets whether the buffer has a Byte Order Mark.

// buffer.rs:L1488:C194
// /// Assign a language to the buffer.

// buffer.rs:L1493:C195
// /// Assign a language to the buffer, blocking for up to 1ms to reparse the buffer.

// buffer.rs:L1520:C196
// /// Assign a language registry to the buffer. This allows the buffer to retrieve

// buffer.rs:L1521:C197
// /// other languages if parts of the buffer are written in different languages.

// buffer.rs:L1532:C198
// /// Assign the line ending type to the buffer.

// buffer.rs:L1547:C199
// /// Assign the buffer [`ModelineSettings`].

// buffer.rs:L1562:C200
// /// Returns the [`ModelineSettings`].

// buffer.rs:L1567:C201
// /// Assign the buffer a new [`Capability`].

// buffer.rs:L1576:C202
// /// This method is called to signal that the buffer has been saved.

// buffer.rs:L1592:C203
// /// Reloads the contents of the buffer from disk.

// buffer.rs:L1597:C204
// /// Reloads the contents of the buffer from disk using the specified encoding.

// buffer.rs:L1598:C205
// ///

// buffer.rs:L1599:C206
// /// This bypasses automatic encoding detection heuristics (like BOM checks) for non-Unicode encodings,

// buffer.rs:L1600:C207
// /// allowing users to force a specific interpretation of the bytes.

// buffer.rs:L1700:C208
// /// This method is called to signal that the buffer has been reloaded.

// buffer.rs:L1718:C209
// /// Updates the [`File`] backing this buffer. This should be called when

// buffer.rs:L1719:C210
// /// the file has changed or has been deleted.

// buffer.rs:L1758:C211
// /// Returns the primary [`Language`] assigned to this [`Buffer`].

// buffer.rs:L1763:C212
// /// Returns the [`Language`] at the given location.

// buffer.rs:L1780:C213
// /// Returns each [`Language`] for the active syntax layers at the given location.

// buffer.rs:L1789:C214
// // For combined injections, check if offset is within the actual sub-ranges.

// buffer.rs:L1806:C215
// /// An integer version number that accounts for all updates besides

// buffer.rs:L1807:C216
// /// the buffer's text itself (which is versioned via a version vector).

// buffer.rs:L1812:C217
// /// Whether the buffer is being parsed in the background.

// buffer.rs:L1818:C218
// /// Indicates whether the buffer contains any regions that may be

// buffer.rs:L1819:C219
// /// written in a language that hasn't been loaded yet.

// buffer.rs:L1824:C220
// /// Sets the sync parse timeout for this buffer.

// buffer.rs:L1825:C221
// ///

// buffer.rs:L1826:C222
// /// Setting this to `None` disables sync parsing entirely.

// buffer.rs:L1844:C223
// /// Called after an edit to synchronize the buffer's main parse tree with

// buffer.rs:L1845:C224
// /// the buffer's new underlying state.

// buffer.rs:L1846:C225
// ///

// buffer.rs:L1847:C226
// /// Locks the syntax map and interpolates the edits since the last reparse

// buffer.rs:L1848:C227
// /// into the foreground syntax tree.

// buffer.rs:L1849:C228
// ///

// buffer.rs:L1850:C229
// /// Then takes a stable snapshot of the syntax map before unlocking it.

// buffer.rs:L1851:C230
// /// The snapshot with the interpolated edits is sent to a background thread,

// buffer.rs:L1852:C231
// /// where we ask Tree-sitter to perform an incremental parse.

// buffer.rs:L1853:C232
// ///

// buffer.rs:L1854:C233
// /// Meanwhile, in the foreground if `may_block` is true, we block the main

// buffer.rs:L1855:C234
// /// thread for up to 1ms waiting on the parse to complete. As soon as it

// buffer.rs:L1856:C235
// /// completes, we proceed synchronously, unless a 1ms timeout elapses.

// buffer.rs:L1857:C236
// ///

// buffer.rs:L1858:C237
// /// If we time out waiting on the parse, we spawn a second task waiting

// buffer.rs:L1859:C238
// /// until the parse does complete and return with the interpolated tree still

// buffer.rs:L1860:C239
// /// in the foreground. When the background parse completes, call back into

// buffer.rs:L1861:C240
// /// the main thread and assign the foreground parse state.

// buffer.rs:L1862:C241
// ///

// buffer.rs:L1863:C242
// /// If the buffer or grammar changed since the start of the background parse,

// buffer.rs:L1864:C243
// /// initiate an additional reparse recursively. To avoid concurrent parses

// buffer.rs:L1865:C244
// /// for the same buffer, we only initiate a new parse if we are not already

// buffer.rs:L1866:C245
// /// parsing in the background.

// buffer.rs:L1975:C246
// /// Wait until the buffer is no longer parsing

// buffer.rs:L1987:C247
// /// Assign to the buffer a set of diagnostics created by a given language server.

// buffer.rs:L2071:C248
// // Resolve each edited range to its row in the current buffer and in the

// buffer.rs:L2072:C249
// // buffer before this batch of edits.

// buffer.rs:L2092:C250
// // Build a map containing the suggested indentation for each of the edited lines

// buffer.rs:L2093:C251
// // with respect to the state of the buffer before these edits. This map is keyed

// buffer.rs:L2094:C252
// // by the rows for these lines in the current state of the buffer.

// buffer.rs:L2110:C253
// // Find the indent size based on the language for this row.

// buffer.rs:L2137:C254
// // Compute new suggestions for each line, but only include them in the result

// buffer.rs:L2138:C255
// // if they differ from the old suggestion for that line.

// buffer.rs:L2154:C256
// // Find the indent size based on the language for this row.

// buffer.rs:L2201:C257
// // A line with no indentation has an arbitrary

// buffer.rs:L2202:C258
// // indent kind, so it can adopt the new kind.

// buffer.rs:L2264:C259
// /// Create a minimal edit that will cause the given row to be indented

// buffer.rs:L2265:C260
// /// with the given size. After applying this edit, the length of the line

// buffer.rs:L2266:C261
// /// will always be at least `new_size.len`.

// buffer.rs:L2301:C262
// /// Spawns a background task that asynchronously computes a `Diff` between the buffer's text

// buffer.rs:L2302:C263
// /// and the given new text.

// buffer.rs:L2323:C264
// /// Spawns a background task that returns a `Diff` removing trailing whitespace from line ends.

// buffer.rs:L2324:C265
// ///

// buffer.rs:L2325:C266
// /// When `modified_rows` is `Some`, only lines whose row falls within one of the given ranges

// buffer.rs:L2326:C267
// /// are trimmed; when it is `None`, the whole buffer is scanned.

// buffer.rs:L2350:C268
// /// Returns a `Diff` ensuring the buffer ends with a trailing newline.

// buffer.rs:L2351:C269
// ///

// buffer.rs:L2352:C270
// /// When `modified_rows` is `None`, the whole buffer is considered: trailing whitespace and

// buffer.rs:L2353:C271
// /// blank lines at the end of the file are collapsed into a single newline.

// buffer.rs:L2354:C272
// ///

// buffer.rs:L2355:C273
// /// When `modified_rows` is `Some`, the operation is scoped to a "Format Selection": a single

// buffer.rs:L2356:C274
// /// newline is appended only when the last line is non-empty and its row falls within one of

// buffer.rs:L2357:C275
// /// the ranges. Trailing blank lines are left intact so that formatting a selection cannot

// buffer.rs:L2358:C276
// /// delete unselected rows.

// buffer.rs:L2406:C277
// /// Applies a diff to the buffer. If the buffer has changed since the given diff was

// buffer.rs:L2407:C278
// /// calculated, then adjust the diff to account for those changes, and discard any

// buffer.rs:L2408:C279
// /// parts of the diff that conflict with those changes.

// buffer.rs:L2415:C280
// // If the edit occurs after a diff hunk, then it does not

// buffer.rs:L2416:C281
// // affect that hunk.

// buffer.rs:L2420:C282
// // If the edit precedes the diff hunk, then adjust the hunk

// buffer.rs:L2421:C283
// // to reflect the edit.

// buffer.rs:L2426:C284
// // If the edit intersects a diff hunk, then discard that hunk.

// buffer.rs:L2458:C285
// /// Checks if the buffer has unsaved changes.

// buffer.rs:L2474:C286
// /// Marks the buffer as having a conflict regardless of current buffer state.

// buffer.rs:L2480:C287
// /// Checks if the buffer and its file have both changed since the buffer

// buffer.rs:L2481:C288
// /// was last saved or reloaded.

// buffer.rs:L2502:C289
// /// Gets a [`Subscription`] that tracks all of the changes to the buffer's text.

// buffer.rs:L2507:C290
// /// Registers a set that receives this buffer's id whenever the buffer changes.

// buffer.rs:L2508:C291
// ///

// buffer.rs:L2509:C292
// /// This allows downstream code to check if the buffer's text has changed without

// buffer.rs:L2510:C293
// /// waiting for an effect cycle, which would be required if using eents.

// buffer.rs:L2520:C294
// /// Inserts this buffer's id into every set registered with [`Buffer::record_changes`].

// buffer.rs:L2533:C295
// /// Starts a transaction, if one is not already in-progress. When undoing or

// buffer.rs:L2534:C296
// /// redoing edits, all of the edits performed within a transaction are undone

// buffer.rs:L2535:C297
// /// or redone together.

// buffer.rs:L2540:C298
// /// Starts a transaction, providing the current time. Subsequent transactions

// buffer.rs:L2541:C299
// /// that occur within a short period of time will be grouped together. This

// buffer.rs:L2542:C300
// /// is controlled by the buffer's undo grouping duration.

// buffer.rs:L2551:C301
// /// Terminates the current transaction, if this is the outermost transaction.

// buffer.rs:L2564:C302
// /// Terminates the current transaction, providing the current time. Subsequent transactions

// buffer.rs:L2565:C303
// /// that occur within a short period of time will be grouped together. This

// buffer.rs:L2566:C304
// /// is controlled by the buffer's undo grouping duration.

// buffer.rs:L2596:C305
// /// Manually add a transaction to the buffer's undo history.

// buffer.rs:L2601:C306
// /// Differs from `push_transaction` in that it does not clear the redo

// buffer.rs:L2602:C307
// /// stack. Intended to be used to create a parent transaction to merge

// buffer.rs:L2603:C308
// /// potential child transactions into.

// buffer.rs:L2604:C309
// ///

// buffer.rs:L2605:C310
// /// The caller is responsible for removing it from the undo history using

// buffer.rs:L2606:C311
// /// `forget_transaction` if no edits are merged into it. Otherwise, if edits

// buffer.rs:L2607:C312
// /// are merged into this transaction, the caller is responsible for ensuring

// buffer.rs:L2608:C313
// /// the redo stack is cleared. The easiest way to ensure the redo stack is

// buffer.rs:L2609:C314
// /// cleared is to create transactions with the usual `start_transaction` and

// buffer.rs:L2610:C315
// /// `end_transaction` methods and merging the resulting transactions into

// buffer.rs:L2611:C316
// /// the transaction created by this method

// buffer.rs:L2616:C317
// /// Prevent the last transaction from being grouped with any subsequent transactions,

// buffer.rs:L2617:C318
// /// even if they occur with the buffer's undo grouping duration.

// buffer.rs:L2622:C319
// /// Manually group all changes since a given transaction.

// buffer.rs:L2627:C320
// /// Manually remove a transaction from the buffer's undo history

// buffer.rs:L2632:C321
// /// Retrieve a transaction from the buffer's undo history

// buffer.rs:L2637:C322
// /// Manually merge two transactions in the buffer's undo history.

// buffer.rs:L2642:C323
// /// Waits for the buffer to receive operations with the given timestamps.

// buffer.rs:L2650:C324
// /// Waits for the buffer to receive the operations necessary for resolving the given anchors.

// buffer.rs:L2658:C325
// /// Waits for the buffer to receive operations up to the given version.

// buffer.rs:L2666:C326
// /// Forces all futures returned by [`Buffer::wait_for_version`], [`Buffer::wait_for_edits`], or

// buffer.rs:L2667:C327
// /// [`Buffer::wait_for_version`] to resolve with an error.

// buffer.rs:L2672:C328
// /// Resolves with the id of the edit that applied the pending autoindent, if it changed anything.

// buffer.rs:L2685:C329
// /// Stores a set of selections that should be broadcasted to all of the buffer's replicas.

// buffer.rs:L2717:C330
// /// Clears the selections, so that other replicas of the buffer do not see any selections for

// buffer.rs:L2718:C331
// /// this replica.

// buffer.rs:L2755:C332
// /// Replaces the buffer's entire text.

// buffer.rs:L2764:C333
// /// Appends the given text to the end of the buffer.

// buffer.rs:L2772:C334
// /// Applies the given edits to the buffer. Each edit is specified as a range of text to

// buffer.rs:L2773:C335
// /// delete, and a string of text to insert at that location. Adjacent edits are coalesced.

// buffer.rs:L2774:C336
// /// Inserted text is normalized to LF line endings before being applied.

// buffer.rs:L2775:C337
// ///

// buffer.rs:L2776:C338
// /// If an [`AutoindentMode`] is provided, then the buffer will enqueue an auto-indent

// buffer.rs:L2777:C339
// /// request for the edited ranges, which will be processed when the buffer finishes

// buffer.rs:L2778:C340
// /// parsing.

// buffer.rs:L2779:C341
// ///

// buffer.rs:L2780:C342
// /// Parsing takes place at the end of a transaction, and may compute synchronously

// buffer.rs:L2781:C343
// /// or asynchronously, depending on the changes.

// buffer.rs:L2802:C344
// /// Like [`edit`](Self::edit), but preserves the following line's

// buffer.rs:L2803:C345
// /// indentation when the inserted text ends with a newline.

// buffer.rs:L2824:C346
// /// Like [`edit`](Self::edit), but does not coalesce adjacent edits.

// buffer.rs:L2858:C347
// // Skip invalid edits and coalesce contiguous ones.

// buffer.rs:L2915:C348
// // The auto-indent setting is not present in editorconfigs, hence

// buffer.rs:L2916:C349
// // we can avoid passing the file here.

// buffer.rs:L2936:C350
// // Decide what range of the insertion to auto-indent, and whether

// buffer.rs:L2937:C351
// // the first line of the insertion should be considered a newly-inserted line

// buffer.rs:L2938:C352
// // or an edit to an existing line.

// buffer.rs:L2955:C353
// // When the insertion introduces a line boundary, exclude

// buffer.rs:L2956:C354
// // the adjacent pre-existing line from auto-indentation.

// buffer.rs:L2995:C355
// // Avoid auto-indenting the line after the edit.

// buffer.rs:L3090:C356
// // Inserts newlines at the given position to create an empty line, returning the start of the new line.

// buffer.rs:L3091:C357
// // You can also request the insertion of empty lines above and below the line starting at the returned point.

// buffer.rs:L3145:C358
// /// Applies the given remote operations to the buffer.

// buffer.rs:L3172:C359
// // Notify independently of whether the buffer was edited as the operations could include a

// buffer.rs:L3173:C360
// // selection update.

// buffer.rs:L3312:C361
// /// Removes the selections for a given peer.

// buffer.rs:L3318:C362
// /// Undoes the most recent transaction.

// buffer.rs:L3333:C363
// /// Manually undoes a specific transaction in the buffer's undo history.

// buffer.rs:L3350:C364
// /// Manually undoes all changes after a given transaction in the buffer's undo history.

// buffer.rs:L3378:C365
// /// Manually redoes a specific transaction in the buffer's redo history.

// buffer.rs:L3411:C366
// /// Manually undoes all changes until a given transaction in the buffer's redo history.

// buffer.rs:L3431:C367
// /// Override current completion triggers with the user-provided completion triggers.

// buffer.rs:L3463:C368
// /// Returns a list of strings which trigger a completion menu for this language.

// buffer.rs:L3464:C369
// /// Usually this is driven by LSP server which returns a list of trigger characters for completions.

// buffer.rs:L3469:C370
// /// Call this directly after performing edits to prevent the preview tab

// buffer.rs:L3470:C371
// /// from being dismissed by those edits. It causes `should_dismiss_preview`

// buffer.rs:L3471:C372
// /// to return false until there are additional edits.

// buffer.rs:L3476:C373
// /// Whether we should preserve the preview status of a tab containing this buffer.

// buffer.rs:L3485:C374
// // TODO: see if ep can use this instead of Buffer::branch

// buffer.rs:L3641:C375
// /// Returns [`IndentSize`] for a given line that respects user settings and

// buffer.rs:L3642:C376
// /// language preferences.

// buffer.rs:L3647:C377
// /// The indentation that the block comment closed on `position`'s row belongs

// buffer.rs:L3648:C378
// /// at, or `None` if that row is not the closing line of a multi-line block

// buffer.rs:L3649:C379
// /// comment.

// buffer.rs:L3650:C380
// ///

// buffer.rs:L3651:C381
// /// A closing delimiter is conventionally indented one column past its opening

// buffer.rs:L3652:C382
// /// delimiter, so that it lines up with the comment's prefixes:

// buffer.rs:L3653:C383
// ///

// buffer.rs:L3654:C384
// /// ```text

// buffer.rs:L3655:C385
// /// /**

// buffer.rs:L3656:C386
// ///  * doc

// buffer.rs:L3657:C387
// ///  */

// buffer.rs:L3658:C388
// /// ```

// buffer.rs:L3659:C389
// ///

// buffer.rs:L3660:C390
// /// That extra column belongs to the comment rather than to the surrounding

// buffer.rs:L3661:C391
// /// code, which makes the closing row's own indentation a poor basis for

// buffer.rs:L3662:C392
// /// indenting whatever follows it. The opening row's indentation is used

// buffer.rs:L3663:C393
// /// instead.

// buffer.rs:L3664:C394
// ///

// buffer.rs:L3665:C395
// /// Requires the row to hold nothing but whitespace and the closing delimiter,

// buffer.rs:L3666:C396
// /// and `position` to be at or past the end of that delimiter, so that

// buffer.rs:L3667:C397
// /// splitting the delimiter itself is left alone. Also requires the syntax node

// buffer.rs:L3668:C398
// /// containing the delimiter to end there, so that a line which merely looks

// buffer.rs:L3669:C399
// /// like a closing delimiter is not mistaken for one.

// buffer.rs:L3675:C400
// // A few languages describe a string literal in `block_comment` rather

// buffer.rs:L3676:C401
// // than a comment (Python's `"""`), so either scope is accepted. Relying

// buffer.rs:L3677:C402
// // on the override scope keeps this out of the business of guessing at

// buffer.rs:L3678:C403
// // grammar node names.

// buffer.rs:L3716:C404
// /// Like [`Self::indent_size_for_line`], but reports the indentation a row

// buffer.rs:L3717:C405
// /// logically sits at, which differs from its physical indentation on the

// buffer.rs:L3718:C406
// /// closing line of a block comment. See [`Self::block_comment_closing_indent`].

// buffer.rs:L3724:C407
// /// Returns [`IndentSize`] for a given position that respects user settings

// buffer.rs:L3725:C408
// /// and language preferences.

// buffer.rs:L3735:C409
// /// Retrieve the suggested indent size for all of the given rows. The unit of indentation

// buffer.rs:L3736:C410
// /// is passed in as `single_indent_size`.

// buffer.rs:L3782:C411
// // Find the suggested indentation ranges based on the syntax tree.

// buffer.rs:L3875:C412
// // find the innermost indent range containing this outdent_position

// buffer.rs:L3876:C413
// // set its end to the outdent position

// buffer.rs:L3887:C414
// // Find the suggested indentation increases and decreased based on regexes.

// buffer.rs:L4095:C415
// /// Iterates over chunks of text in the given range of the buffer. Text is chunked

// buffer.rs:L4096:C416
// /// in an arbitrary way due to being stored in a [`Rope`](text::Rope). The text is also

// buffer.rs:L4097:C417
// /// returned in chunks where each chunk has a single syntax highlighting style and

// buffer.rs:L4098:C418
// /// diagnostic status.

// buffer.rs:L4227:C419
// /// Invokes the given callback for each line of text in the given range of the buffer.

// buffer.rs:L4228:C420
// /// Uses callback to avoid allocating a string for each line.

// buffer.rs:L4248:C421
// /// Iterates over every [`SyntaxLayer`] in the buffer.

// buffer.rs:L4285:C422
// /// Returns whether the buffer's language, or the language of any of its syntax layers, has

// buffer.rs:L4286:C423
// /// wrap characters. Read from the syntax map's summary, without visiting the layers.

// buffer.rs:L4312:C424
// /// Returns the [`ModelineSettings`].

// buffer.rs:L4321:C425
// /// Returns the main [`Language`].

// buffer.rs:L4326:C426
// /// Returns the [`Language`] at the given location.

// buffer.rs:L4333:C427
// /// Returns the settings for the language at the given location.

// buffer.rs:L4346:C428
// /// Returns the [`LanguageScope`] at the given location.

// buffer.rs:L4353:C429
// // Use the layer that has the smallest node intersecting the given point.

// buffer.rs:L4370:C430
// // `Range::contains` is end-exclusive, which rejects every node at EOF

// buffer.rs:L4371:C431
// // (including the root). Accept the end boundary only at the buffer's end,

// buffer.rs:L4372:C432
// // so mid-buffer behavior is unchanged.

// buffer.rs:L4413:C433
// /// Returns a tuple of the range and character kind of the word

// buffer.rs:L4414:C434
// /// surrounding the given position.

// buffer.rs:L4450:C435
// /// Moves the TreeCursor to the smallest descendant or ancestor syntax node enclosing the given

// buffer.rs:L4451:C436
// /// range. When `require_larger` is true, the node found must be larger than the query range.

// buffer.rs:L4452:C437
// ///

// buffer.rs:L4453:C438
// /// Returns true if a node was found, and false otherwise. In the `false` case the cursor will

// buffer.rs:L4454:C439
// /// be moved to the root of the tree.

// buffer.rs:L4464:C440
// // When the query range is empty and the current node starts after it, move to the

// buffer.rs:L4465:C441
// // previous sibling to find the node the containing node.

// buffer.rs:L4471:C442
// // When the query range is non-empty and the current node ends exactly at the start,

// buffer.rs:L4472:C443
// // move to the next sibling to find a node that extends beyond the start.

// buffer.rs:L4491:C444
// // Descend into the current node.

// buffer.rs:L4513:C445
// // Find the node that both contains the range and is larger than it.

// buffer.rs:L4521:C446
// // For an empty range, try to find another node immediately to the right of the range.

// buffer.rs:L4537:C447
// // If there is a candidate node on both sides of the (empty) range, then

// buffer.rs:L4538:C448
// // decide between the two by favoring a named node over an anonymous token.

// buffer.rs:L4539:C449
// // If both nodes are the same in that regard, favor the right one.

// buffer.rs:L4558:C450
// /// Find the previous sibling syntax node at the given range.

// buffer.rs:L4559:C451
// ///

// buffer.rs:L4560:C452
// /// This function locates the syntax node that precedes the node containing

// buffer.rs:L4561:C453
// /// the given range. It searches hierarchically by:

// buffer.rs:L4562:C454
// /// 1. Finding the node that contains the given range

// buffer.rs:L4563:C455
// /// 2. Looking for the previous sibling at the same tree level

// buffer.rs:L4564:C456
// /// 3. If no sibling is found, moving up to parent levels and searching for siblings

// buffer.rs:L4565:C457
// ///

// buffer.rs:L4566:C458
// /// Returns `None` if there is no previous sibling at any ancestor level.

// buffer.rs:L4580:C459
// // Find the node that contains the range

// buffer.rs:L4585:C460
// // Look for the previous sibling, moving up ancestor levels if needed

// buffer.rs:L4599:C461
// // No sibling found at this level, try moving up to parent

// buffer.rs:L4609:C462
// /// Find the next sibling syntax node at the given range.

// buffer.rs:L4610:C463
// ///

// buffer.rs:L4611:C464
// /// This function locates the syntax node that follows the node containing

// buffer.rs:L4612:C465
// /// the given range. It searches hierarchically by:

// buffer.rs:L4613:C466
// /// 1. Finding the node that contains the given range

// buffer.rs:L4614:C467
// /// 2. Looking for the next sibling at the same tree level

// buffer.rs:L4615:C468
// /// 3. If no sibling is found, moving up to parent levels and searching for siblings

// buffer.rs:L4616:C469
// ///

// buffer.rs:L4617:C470
// /// Returns `None` if there is no next sibling at any ancestor level.

// buffer.rs:L4631:C471
// // Find the node that contains the range

// buffer.rs:L4636:C472
// // Look for the next sibling, moving up ancestor levels if needed

// buffer.rs:L4650:C473
// // No sibling found at this level, try moving up to parent

// buffer.rs:L4660:C474
// /// Returns the outline for the buffer.

// buffer.rs:L4661:C475
// ///

// buffer.rs:L4662:C476
// /// This method allows passing an optional [`SyntaxTheme`] to

// buffer.rs:L4663:C477
// /// syntax-highlight the returned symbols.

// buffer.rs:L4668:C478
// /// Returns all the symbols that contain the given position.

// buffer.rs:L4669:C479
// ///

// buffer.rs:L4670:C480
// /// This method allows passing an optional [`SyntaxTheme`] to

// buffer.rs:L4671:C481
// /// syntax-highlight the returned symbols.

// buffer.rs:L4830:C482
// // Assign depths based on containment relationships and convert to anchors.

// buffer.rs:L5001:C483
// // We'll calculate the depth later

// buffer.rs:L5013:C484
// /// For each grammar in the language, runs the provided

// buffer.rs:L5014:C485
// /// [`tree_sitter::Query`] against the given range.

// buffer.rs:L5158:C486
// /// Returns anchor ranges for any matches of the redaction query.

// buffer.rs:L5159:C487
// /// The buffer can be associated with multiple languages, and the redaction query associated with each

// buffer.rs:L5160:C488
// /// will be run on the relevant section of the buffer.

// buffer.rs:L5239:C489
// /// Returns selections for remote peers intersecting the given range.

// buffer.rs:L5279:C490
// /// Returns if the buffer contains any diagnostics.

// buffer.rs:L5284:C491
// /// Returns all the diagnostics intersecting the given range.

// buffer.rs:L5298:C492
// /// Returns the stored entries that intersect the given range, with their ranges

// buffer.rs:L5299:C493
// /// and related information left in the buffer's own coordinates.

// buffer.rs:L5312:C494
// /// Returns the stored entries that intersect the given range along with the

// buffer.rs:L5313:C495
// /// language server that produced each diagnostic.

// buffer.rs:L5345:C496
// // when range is equal, sort by diagnostic severity

// buffer.rs:L5347:C497
// // and stabilize order with group_id

// buffer.rs:L5357:C498
// /// Returns all the diagnostic groups associated with the given

// buffer.rs:L5358:C499
// /// language server ID. If no language server ID is provided,

// buffer.rs:L5359:C500
// /// all diagnostics groups are returned.

// buffer.rs:L5385:C501
// /// Returns an iterator over the diagnostics for the given group.

// buffer.rs:L5398:C502
// /// An integer version number that accounts for all updates besides

// buffer.rs:L5399:C503
// /// the buffer's text itself (which is versioned via a version vector).

// buffer.rs:L5404:C504
// /// An integer version that changes when the buffer's syntax changes.

// buffer.rs:L5409:C505
// /// Returns a snapshot of underlying file.

// buffer.rs:L5473:C506
// // Skip empty and "words" starting with digits as a heuristic to reduce useless completions

// buffer.rs:L5489:C507
// /// A configuration to use when producing styled text chunks.

// buffer.rs:L5492:C508
// /// Whether to highlight text chunks using tree-sitter.

// buffer.rs:L5494:C509
// /// Whether to highlight text chunks based on the diagnostics data.

// buffer.rs:L5499:C510
// /// Only returns words with all chars from the fuzzy string in them.

// buffer.rs:L5501:C511
// /// Skips words that start with a digit.

// buffer.rs:L5503:C512
// /// Buffer offset range, to look for words.

// buffer.rs:L5618:C513
// /// Seeks to the given byte offset in the buffer.

// buffer.rs:L5649:C514
// // Reuse existing highlights stack, as the new range is a subrange of the old one.

// buffer.rs:L5674:C515
// // We cannot obtain new highlights for a language-aware buffer iterator, as we don't have a buffer snapshot.

// buffer.rs:L5675:C516
// // Seeking such BufferChunks is not supported.

// buffer.rs:L5719:C517
// /// The current byte offset in the buffer.

// buffer.rs:L5919:C518
// /// Returns an [`IndentSize`] representing the given spaces.

// buffer.rs:L5927:C519
// /// Returns an [`IndentSize`] representing a tab.

// buffer.rs:L5935:C520
// /// An iterator over the characters represented by this [`IndentSize`].

// buffer.rs:L5940:C521
// /// The character representation of this [`IndentSize`].

// buffer.rs:L5948:C522
// /// Consumes the current [`IndentSize`] and returns a new one that has

// buffer.rs:L5949:C523
// /// been shrunk or enlarged by the given size along the given direction.

// buffer.rs:L5969:C524
// /// Returns the number of indentation characters to remove when outdenting to the

// buffer.rs:L5970:C525
// /// previous editor tab stop.

// buffer.rs:L6017:C526
// // Mirror worktree::Worktree::absolutize: an empty relative path refers to the root itself.

// buffer.rs:L6180:C527
// /// Find all of the ranges of whitespace that occur at the ends of lines

// buffer.rs:L6181:C528
// /// in the given rope.

// buffer.rs:L6182:C529
// ///

// buffer.rs:L6183:C530
// /// This could also be done with a regex search, but this implementation

// buffer.rs:L6184:C531
// /// avoids copying text.

// buffer.rs:L6185:C532
// /// Returns the byte ranges of trailing whitespace at the end of each line.

// buffer.rs:L6186:C533
// ///

// buffer.rs:L6187:C534
// /// When `row_ranges` is `Some`, only lines whose row falls within one of the ranges are

// buffer.rs:L6188:C535
// /// included. The single pass keeps filtering cheap, avoiding collecting every range up front.
