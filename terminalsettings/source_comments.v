module terminalsettings

// Exact production comments retained from crates/settings_content/src/terminal.rs.
// Rust line 12
// /// What shell to use when opening a terminal.
// Rust line 13
// ///
// Rust line 14
// /// Default: system
// Rust line 16
// /// What working directory to use when launching the terminal
// Rust line 17
// ///
// Rust line 18
// /// Default: current_project_directory
// Rust line 20
// /// Any key-value pairs added to this list will be added to the terminal's
// Rust line 21
// /// environment. Use `:` to separate multiple values.
// Rust line 22
// ///
// Rust line 23
// /// Default: {}
// Rust line 25
// /// Activates the python virtual environment, if one is found, in the
// Rust line 26
// /// terminal's working directory (as resolved by the working_directory
// Rust line 27
// /// setting). Set this to "off" to disable this behavior.
// Rust line 28
// ///
// Rust line 29
// /// Default: on
// Rust line 31
// /// Regexes used to identify paths for hyperlink navigation.
// Rust line 32
// ///
// Rust line 33
// /// Default:
// Rust line 34
// ///
// Rust line 35
// /// ```json
// Rust line 36
// /// {
// Rust line 37
// ///   "terminal": {
// Rust line 38
// ///     "path_hyperlink_regexes": [
// Rust line 39
// ///       // Python-style diagnostics
// Rust line 40
// ///       "File \"(?<path>[^\"]+)\", line (?<line>[0-9]+)",
// Rust line 41
// ///       // Common path syntax with optional line, column, description, trailing punctuation, or
// Rust line 42
// ///       // surrounding symbols or quotes
// Rust line 43
// ///       [
// Rust line 44
// ///         "(?x)",
// Rust line 45
// ///         "(?<path>",
// Rust line 46
// ///         "    (",
// Rust line 47
// ///         "        # multi-char path: first char (not opening delimiter, space, or box drawing char)",
// Rust line 48
// ///         "        [^({\\[<\"'`\\ \\u2500-\\u257F]",
// Rust line 49
// ///         "        # middle chars: non-space, and colon/paren only if not followed by digit/paren/space",
// Rust line 50
// ///         "        ([^\\ :(]|[:(][^0-9()\\ ])*",
// Rust line 51
// ///         "        # last char: not closing delimiter or colon",
// Rust line 52
// ///         "        [^()}\\]>\"'`.,;:\\ ]",
// Rust line 53
// ///         "    |",
// Rust line 54
// ///         "        # single-char path: not delimiter, punctuation, space, or box drawing char",
// Rust line 55
// ///         "        [^(){}\\[\\]<>\"'`.,;:\\ \\u2500-\\u257F]",
// Rust line 56
// ///         "    )",
// Rust line 57
// ///         "    # optional line/column suffix (included in path for PathWithPosition::parse_str)",
// Rust line 58
// ///         "    (:+[0-9]+(:[0-9]+)?|:?\\([0-9]+([,:]?[0-9]+)?\\))?",
// Rust line 59
// ///         ")"
// Rust line 60
// ///       ]
// Rust line 61
// ///     ]
// Rust line 62
// ///   }
// Rust line 63
// /// }
// Rust line 64
// /// ```
// Rust line 65
// ///
// Rust line 66
// /// Use `"..."` to add regexes without repeating Zed's defaults. In project
// Rust line 67
// /// settings, it extends the user or parent configuration value. Omit
// Rust line 68
// /// `"..."` to replace the inherited list. Set `[]` to clear it. Omitting this
// Rust line 69
// /// setting keeps the inherited list.
// Rust line 70
// ///
// Rust line 71
// /// ```json
// Rust line 72
// /// {
// Rust line 73
// ///   "terminal": {
// Rust line 74
// ///     "path_hyperlink_regexes": [
// Rust line 75
// ///       "\\s+(-->|:::|at) (?<link>(?<path>.+?))(:$|$)",
// Rust line 76
// ///       "\\s+(Compiling|Checking|Documenting) [^(]+\\((?<link>(?<path>.+))\\)",
// Rust line 77
// ///       "..."
// Rust line 78
// ///     ]
// Rust line 79
// ///   }
// Rust line 80
// /// }
// Rust line 81
// /// ```
// Rust line 82
// ///
// Rust line 83
// /// Inherited regexes are inserted at `"..."`, and duplicates keep their first
// Rust line 84
// /// occurrence. Regexes are duplicates when their text is identical after
// Rust line 85
// /// joining multiline entries with newlines.
// Rust line 86
// ///
// Rust line 87
// /// Each regex can be a single string or an array of strings joined with
// Rust line 88
// /// newlines. The marker is recognized only as a top-level string. To use
// Rust line 89
// /// `...` as a regex matching three characters, write `["..."]` as an entry.
// Rust line 90
// /// A `"..."` line inside a multiline entry is always regex text.
// Rust line 91
// ///
// Rust line 92
// /// The optional named capture `path` selects the hyperlink target. Without
// Rust line 93
// /// it, the entire match is the target. With `path`, `line` and `column`
// Rust line 94
// /// specify the position. Without a captured `line`, built-in suffix
// Rust line 95
// /// processing parses `line:column` and `(line,column)` variants. The optional
// Rust line 96
// /// `link` capture selects the clickable text, otherwise the entire match is
// Rust line 97
// /// clickable.
// Rust line 98
// ///
// Rust line 99
// /// Processing stops at the first regex that matches the terminal line, even
// Rust line 100
// /// if the cursor is outside its clickable text. Put more specific regexes
// Rust line 101
// /// before broader ones. Regexes use Rust's `regex` syntax. Invalid regexes
// Rust line 102
// /// are logged and ignored. The `path_hyperlink_timeout_ms` setting controls
// Rust line 103
// /// the discovery timeout. Setting it to `0` disables path hyperlinks.
// Rust line 105
// /// Timeout for hover and Cmd-click path hyperlink discovery in milliseconds.
// Rust line 106
// ///
// Rust line 107
// /// Default: 1
// Rust line 116
// /// Sets the terminal's font size.
// Rust line 117
// ///
// Rust line 118
// /// If this option is not included,
// Rust line 119
// /// the terminal will default to matching the buffer's font size.
// Rust line 121
// /// Sets the terminal's font family.
// Rust line 122
// ///
// Rust line 123
// /// If this option is not included,
// Rust line 124
// /// the terminal will default to matching the buffer's font family.
// Rust line 127
// /// Sets the terminal's font fallbacks.
// Rust line 128
// ///
// Rust line 129
// /// If this option is not included,
// Rust line 130
// /// the terminal will default to matching the buffer's font fallbacks.
// Rust line 134
// /// Sets the terminal's line height.
// Rust line 135
// ///
// Rust line 136
// /// Default: standard
// Rust line 139
// /// Sets the terminal's font weight in CSS weight units 0-900.
// Rust line 141
// /// Default cursor shape for the terminal.
// Rust line 142
// /// Can be "bar", "block", "underline", or "hollow".
// Rust line 143
// ///
// Rust line 144
// /// Default: "block"
// Rust line 146
// /// Sets the cursor blinking behavior in the terminal.
// Rust line 147
// ///
// Rust line 148
// /// Default: terminal_controlled
// Rust line 150
// /// Sets whether Alternate Scroll mode (code: ?1007) is active by default.
// Rust line 151
// /// Alternate Scroll mode converts mouse scroll events into up / down key
// Rust line 152
// /// presses when in the alternate screen (e.g. when running applications
// Rust line 153
// /// like vim or  less). The terminal can still set and unset this mode.
// Rust line 154
// ///
// Rust line 155
// /// Default: on
// Rust line 157
// /// Sets whether the option key behaves as the meta key.
// Rust line 158
// ///
// Rust line 159
// /// Default: false
// Rust line 161
// /// Whether or not selecting text in the terminal will automatically
// Rust line 162
// /// copy to the system clipboard.
// Rust line 163
// ///
// Rust line 164
// /// Default: false
// Rust line 166
// /// Whether to keep the text selection after copying it to the clipboard.
// Rust line 167
// ///
// Rust line 168
// /// Default: true
// Rust line 170
// /// Whether cmd-click (ctrl-click on Linux and Windows) opens hyperlinks even
// Rust line 171
// /// when the terminal application has enabled mouse reporting (e.g. vim with
// Rust line 172
// /// mouse=a, htop). When false, these clicks are forwarded to the application
// Rust line 173
// /// instead, and hyperlinks can still be opened with shift-cmd-click
// Rust line 174
// /// (shift-ctrl-click).
// Rust line 175
// ///
// Rust line 176
// /// Default: true
// Rust line 178
// /// Whether to show the terminal button in the status bar.
// Rust line 179
// ///
// Rust line 180
// /// Default: true
// Rust line 183
// /// Whether the terminal panel should open on startup.
// Rust line 184
// ///
// Rust line 185
// /// Default: false
// Rust line 187
// /// Whether the terminal panel should use flexible (proportional) sizing.
// Rust line 188
// ///
// Rust line 189
// /// Default: true
// Rust line 191
// /// Default width when the terminal is docked to the left or right.
// Rust line 192
// ///
// Rust line 193
// /// Default: 640
// Rust line 195
// /// Default height when the terminal is docked to the bottom.
// Rust line 196
// ///
// Rust line 197
// /// Default: 320
// Rust line 199
// /// The maximum number of lines to keep in the scrollback history.
// Rust line 200
// /// Maximum allowed value is 100_000, all values above that will be treated as 100_000.
// Rust line 201
// /// 0 disables the scrolling.
// Rust line 202
// /// Existing terminals will not pick up this change until they are recreated.
// Rust line 203
// /// See <a href="https://github.com/alacritty/alacritty/blob/cb3a79dbf6472740daca8440d5166c1d4af5029e/extra/man/alacritty.5.scd?plain=1#L207-L213">Alacritty documentation</a> for more information.
// Rust line 204
// ///
// Rust line 205
// /// Default: 10_000
// Rust line 207
// /// The multiplier for scrolling with the mouse wheel.
// Rust line 208
// ///
// Rust line 209
// /// Default: 1.0
// Rust line 211
// /// Toolbar related settings
// Rust line 213
// /// Scrollbar-related settings
// Rust line 215
// /// The minimum APCA perceptual contrast between foreground and background colors.
// Rust line 216
// ///
// Rust line 217
// /// APCA (Accessible Perceptual Contrast Algorithm) is more accurate than WCAG 2.x,
// Rust line 218
// /// especially for dark mode. Values range from 0 to 106.
// Rust line 219
// ///
// Rust line 220
// /// Based on APCA Readability Criterion (ARC) Bronze Simple Mode:
// Rust line 221
// /// https://readtech.org/ARC/tests/bronze-simple-mode/
// Rust line 222
// /// - 0: No contrast adjustment
// Rust line 223
// /// - 45: Minimum for large fluent text (36px+)
// Rust line 224
// /// - 60: Minimum for other content text
// Rust line 225
// /// - 75: Minimum for body text
// Rust line 226
// /// - 90: Preferred for body text
// Rust line 227
// ///
// Rust line 228
// /// Default: 45
// Rust line 231
// /// Whether to show a badge on the terminal panel icon with the count of open terminals.
// Rust line 232
// ///
// Rust line 233
// /// Default: false
// Rust line 235
// /// What to do when the `BEL` character (`\a`) is printed to terminal.
// Rust line 236
// ///
// Rust line 237
// /// Default: "off"
// Rust line 253
// /// Shell configuration to open the terminal with.
// Rust line 269
// /// Use the system's default terminal configuration in /etc/passwd
// Rust line 272
// /// Use a specific program with no arguments.
// Rust line 274
// /// Use a specific program with arguments.
// Rust line 276
// /// The program to run.
// Rust line 278
// /// The arguments to pass to the program.
// Rust line 280
// /// An optional string to override the title of the terminal tab
// Rust line 299
// /// Use the current file's directory, falling back to the project directory,
// Rust line 300
// /// then the first project in the workspace.
// Rust line 302
// /// Use the current file's project directory. Fallback to the
// Rust line 303
// /// first project directory strategy if unsuccessful.
// Rust line 305
// /// Use the first project in this workspace's directory. Fallback to using
// Rust line 306
// /// this platform's home directory.
// Rust line 308
// /// Always use this platform's home directory (if it can be found).
// Rust line 310
// /// Always use a specific directory. This value will be shell expanded.
// Rust line 311
// /// If this path is not a valid directory the terminal will default to
// Rust line 312
// /// this platform's home directory  (if it can be found).
// Rust line 321
// /// When to show the scrollbar in the terminal.
// Rust line 322
// ///
// Rust line 323
// /// Default: inherits editor scrollbar settings
// Rust line 330
// /// Use a line height that's comfortable for reading, 1.618
// Rust line 333
// /// Use a standard line height, 1.3. This option is useful for TUIs,
// Rust line 334
// /// particularly if they use box characters
// Rust line 336
// /// Use a custom line height.
// Rust line 350
// /// When to show the scrollbar.
// Rust line 351
// ///
// Rust line 352
// /// Default: auto
// Rust line 369
// /// Show the scrollbar if there's important information or
// Rust line 370
// /// follow the system's configured behavior.
// Rust line 373
// /// Match the system's configured behavior.
// Rust line 375
// /// Always show the scrollbar.
// Rust line 377
// /// Never show the scrollbar.
// Rust line 396
// // todo() -> combine with CursorShape
// Rust line 398
// /// Cursor is a block like `█`.
// Rust line 401
// /// Cursor is an underscore like `_`.
// Rust line 403
// /// Cursor is a vertical bar like `⎸`.
// Rust line 405
// /// Cursor is a hollow box like `▯`.
// Rust line 424
// /// Never blink the cursor, ignoring the terminal mode.
// Rust line 426
// /// Default the cursor blink to off, but allow the terminal to
// Rust line 427
// /// set blinking.
// Rust line 429
// /// Always blink the cursor, ignoring the terminal mode.
// Rust line 452
// // Toolbar related settings
// Rust line 456
// /// Whether to display the terminal title in breadcrumbs inside the terminal pane.
// Rust line 457
// /// Only shown if the terminal title is not empty.
// Rust line 458
// ///
// Rust line 459
// /// The shell running in the terminal needs to be configured to emit the title.
// Rust line 460
// /// Example: `echo -e "\e]2;New Title\007";`
// Rust line 461
// ///
// Rust line 462
// /// Default: true
// Rust line 482
// /// Play an OS-specific alert sound.
// Rust line 485
// /// Do not play any sound.
// Rust line 494
// /// Automatically detect the conda manager
// Rust line 497
// /// Use conda
// Rust line 499
// /// Use mamba
// Rust line 501
// /// Use micromamba
// Rust line 511
// /// Default directories to search for virtual environments, relative
// Rust line 512
// /// to the current working directory. We recommend overriding this
// Rust line 513
// /// in your project's settings, rather than globally.
// Rust line 517
// /// Preferred Conda manager to use when activating Conda environments.
// Rust line 518
// ///
// Rust line 519
// /// Default: auto
// Rust line 573
// // Project layers can still contain an unresolved marker, which must
// Rust line 574
// // not collapse with the literal regex written as ["..."]
