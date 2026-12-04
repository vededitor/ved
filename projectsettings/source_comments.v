module projectsettings

// Every production Rust comment, retained with source locations.
// Rust line 42: Configuration for language servers.
// Rust line 43: 
// Rust line 44: The following settings can be overridden for specific language servers:
// Rust line 45: - initialization_options
// Rust line 46: 
// Rust line 47: To override settings for a language, add an entry for that language server's
// Rust line 48: name to the lsp value.
// Rust line 49: Default: null
// Rust line 50: todo(settings-follow-up)
// Rust line 51: We should change to use a non content type (settings::LspSettings is a content type)
// Rust line 52: Note: Will either require merging with defaults, which also requires deciding where the defaults come from,
// Rust line 53: or case by case deciding which fields are optional and which are actually required.
// Rust line 56: Common language server settings.
// Rust line 59: Configuration for Debugger-related features
// Rust line 62: Settings for context servers used for AI-related features.
// Rust line 65: Default timeout for context server requests in seconds.
// Rust line 68: Configuration for Diagnostics-related features.
// Rust line 71: Configuration for Git-related features
// Rust line 74: Configuration for Node-related features
// Rust line 77: Configuration for how direnv configuration should be loaded
// Rust line 80: Configuration for session-related features
// Rust line 86: Whether or not to restore unsaved buffers on restart.
// Rust line 87: 
// Rust line 88: If this is true, user won't be prompted whether to save/discard
// Rust line 89: dirty files when closing the application.
// Rust line 90: 
// Rust line 91: Default: true
// Rust line 93: Whether or not to skip worktree trust checks.
// Rust line 94: When trusted, project settings are synchronized automatically,
// Rust line 95: language and MCP servers are downloaded and started automatically.
// Rust line 96: 
// Rust line 97: Default: false
// Rust line 103: The path to the Node binary.
// Rust line 105: The path to the npm binary Zed should use (defaults to `.path/../npm`).
// Rust line 107: If enabled, Zed will download its own copy of Node.
// Rust line 121: Common language server settings.
// Rust line 125: Whether to show the LSP servers button in the status bar.
// Rust line 126: 
// Rust line 127: Default: `true`
// Rust line 129: The maximum amount of time to wait for responses from language servers, in seconds.
// Rust line 130: A value of `0` will result in no timeout being applied (causing all LSP responses to wait
// Rust line 131: indefinitely until completed).
// Rust line 132: This should not be used outside of serialization/de-serialization in favor of get_request_timeout.
// Rust line 133: 
// Rust line 134: Default: `120`
// Rust line 136: The maximum line length a buffer may contain before language server features are disabled for the entire buffer.
// Rust line 137: 
// Rust line 138: Default: `20000`
// Rust line 142: Rules for highlighting semantic tokens.
// Rust line 159: Returns the timeout duration for LSP-related interactions, or Duration::ZERO if no timeout should be applied.
// Rust line 160: Zero durations are treated as no timeout by language servers, so code using this in an async context can
// Rust line 161: simply call unwrap_or_default.
// Rust line 170: Timeout in milliseconds for automatically dismissing language server notifications.
// Rust line 171: Set to 0 to disable auto-dismiss.
// Rust line 172: 
// Rust line 173: Default: 5000
// Rust line 189: Whether the context server is enabled.
// Rust line 192: If true, run this server on the remote server when using remote development.
// Rust line 199: Whether the context server is enabled.
// Rust line 202: The URL of the remote context server.
// Rust line 204: Optional authentication configuration for the remote server.
// Rust line 207: Timeout for tool calls in milliseconds.
// Rust line 209: Pre-registered OAuth client credentials for authorization servers that
// Rust line 210: require out-of-band client registration.
// Rust line 215: Whether the context server is enabled.
// Rust line 218: If true, run this server on the remote server when using remote development.
// Rust line 221: The settings for this context server specified by the extension.
// Rust line 222: 
// Rust line 223: Consult the documentation for the context server to see what settings
// Rust line 224: are supported.
// Rust line 310: Pre-registered OAuth client credentials for MCP servers that don't support
// Rust line 311: Dynamic Client Registration.
// Rust line 314: The OAuth client ID obtained from out-of-band registration with the
// Rust line 315: authorization server.
// Rust line 317: The OAuth client secret, if this is a confidential client. For security,
// Rust line 318: prefer providing this interactively; we will prompt and store it in
// Rust line 319: the system keychain.
// Rust line 352: No diagnostics are shown.
// Rust line 385: Determines the severity of the diagnostic that should be moved to.
// Rust line 389: Errors
// Rust line 391: Warnings
// Rust line 393: Information
// Rust line 395: Hints
// Rust line 421: Allows filtering diagnostics that should be moved to.
// Rust line 425: Move to diagnostics of a specific severity.
// Rust line 428: Specify a range of severities to include.
// Rust line 430: Minimum severity to move to. Defaults no "error".
// Rust line 433: Maximum severity to move to. Defaults to "hint".
// Rust line 460: How absolute dates are shown across Git views.
// Rust line 461: 
// Rust line 462: Default: locale
// Rust line 464: Whether or not git integration is enabled.
// Rust line 465: 
// Rust line 466: Default: true
// Rust line 468: Whether or not to show the git gutter.
// Rust line 469: 
// Rust line 470: Default: tracked_files
// Rust line 472: Sets the debounce threshold (in milliseconds) after which changes are reflected in the git gutter.
// Rust line 473: 
// Rust line 474: Default: 0
// Rust line 476: Whether or not to show git blame data inline in
// Rust line 477: the currently focused line.
// Rust line 478: 
// Rust line 479: Default: on
// Rust line 481: Git blame settings.
// Rust line 483: Which information to show in the branch picker.
// Rust line 484: 
// Rust line 485: Default: on
// Rust line 487: Stash picker configuration.
// Rust line 489: How hunks are displayed visually in the editor.
// Rust line 490: 
// Rust line 491: Default: staged_hollow
// Rust line 493: Which base git features diff against.
// Rust line 494: 
// Rust line 495: Default: head
// Rust line 497: How file paths are displayed in the git gutter.
// Rust line 498: 
// Rust line 499: Default: file_name_first
// Rust line 501: Whether to show the stage and restore buttons on diff hunks.
// Rust line 502: 
// Rust line 503: Default: true
// Rust line 505: Directory where git worktrees are created, relative to the repository
// Rust line 506: working directory. When the resolved directory is outside the project
// Rust line 507: root, the project's directory name is automatically appended so that
// Rust line 508: sibling repos don't collide.
// Rust line 509: 
// Rust line 510: Default: ../worktrees
// Rust line 512: Settings for automatically fetching the default branch's remote and the current branch's upstream remote.
// Rust line 518: Whether to automatically fetch in the background.
// Rust line 519: 
// Rust line 520: Default: false
// Rust line 522: How long to wait between automatic fetches, in seconds.
// Rust line 523: Only applies when `enabled` is true. (min: 15)
// Rust line 524: 
// Rust line 525: Default: 60
// Rust line 531: Whether git integration is enabled for showing git status.
// Rust line 532: 
// Rust line 533: Default: true
// Rust line 535: Whether git integration is enabled for showing diffs.
// Rust line 536: 
// Rust line 537: Default: true
// Rust line 575: Whether dates are shown as relative or absolute.
// Rust line 576: 
// Rust line 577: Default: relative
// Rust line 579: Whether or not to show git blame data inline in
// Rust line 580: the currently focused line.
// Rust line 581: 
// Rust line 582: Default: true
// Rust line 584: Whether to only show the inline blame information
// Rust line 585: after a delay once the cursor stops moving.
// Rust line 586: 
// Rust line 587: Default: 0
// Rust line 589: Where to render the blame information when enabled.
// Rust line 590: 
// Rust line 591: Default: inline
// Rust line 593: The amount of padding between the end of the source line and the start
// Rust line 594: of the inline blame in units of columns.
// Rust line 595: 
// Rust line 596: Default: 7
// Rust line 598: The minimum column number to show the inline blame information at
// Rust line 599: 
// Rust line 600: Default: 0
// Rust line 602: Whether to show commit summary as part of the inline blame.
// Rust line 603: 
// Rust line 604: Default: false
// Rust line 610: Whether dates are shown as relative or absolute.
// Rust line 611: 
// Rust line 612: Default: relative
// Rust line 614: Whether to show the avatar of the author of the commit.
// Rust line 615: 
// Rust line 616: Default: true
// Rust line 622: Whether dates are shown as relative or absolute.
// Rust line 623: 
// Rust line 624: Default: relative
// Rust line 678: Whether dates are shown as relative or absolute.
// Rust line 679: 
// Rust line 680: Default: relative
// Rust line 682: Whether to show author name as part of the commit information.
// Rust line 683: 
// Rust line 684: Default: false
// Rust line 700: Whether to show the project diagnostics button in the status bar.
// Rust line 703: Whether or not to include warning diagnostics.
// Rust line 706: Settings for using LSP pull diagnostics mechanism in Zed.
// Rust line 709: Settings for showing inline diagnostics.
// Rust line 715: Whether or not to show inline diagnostics
// Rust line 716: 
// Rust line 717: Default: false
// Rust line 719: Whether to only show the inline diagnostics after a delay after the
// Rust line 720: last editor event.
// Rust line 721: 
// Rust line 722: Default: 150
// Rust line 724: The amount of padding between the end of the source line and the start
// Rust line 725: of the inline diagnostic in units of columns.
// Rust line 726: 
// Rust line 727: Default: 4
// Rust line 729: The minimum column to display inline diagnostics. This setting can be
// Rust line 730: used to horizontally align inline diagnostics at some position. Lines
// Rust line 731: longer than this value will still push diagnostics further to the right.
// Rust line 732: 
// Rust line 733: Default: 0
// Rust line 741: Whether to pull for diagnostics or not.
// Rust line 742: 
// Rust line 743: Default: true
// Rust line 745: Minimum time to wait before pulling diagnostics from the language server(s).
// Rust line 746: 0 turns the debounce off.
// Rust line 747: 
// Rust line 748: Default: 50
// Rust line 933: SettingsObserver observers changes to .zed/{settings, task}.json files in local worktrees
// Rust line 934: (or the equivalent protobuf messages from upstream) and updates local settings
// Rust line 935: and sends notifications downstream.
// Rust line 936: In ssh mode it also monitors ~/.config/zed/{settings, task}.json and sends the content
// Rust line 937: upstream.
