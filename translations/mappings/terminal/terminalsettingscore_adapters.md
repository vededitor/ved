# Terminal settings boundaries

The rank849 port retains all three production functions and every resolved
setting. It reuses `terminalsettings` for the existing wire settings, nested
merge rules and hyperlink-regex behavior, and `taskcore` for the shell variants.
Project overrides are applied only to the source's allowed subset. The input
settings remain borrowed; the resolved result owns its strings, arrays and maps.

The missing GPUI scalar/font and settings-store records have typed local
representations (`Pixels`, `FontWeight`, fallback/features records and
`SettingsContent`). Missing mandatory defaults fail explicitly. Optional font
fields and optional scrollbar inheritance remain optional.

The gate exercises every resolved field, all shell/cursor variants, project
overrides, environment and regex merging, and results surviving destruction of
the input settings. Attaching the result to the native terminal/settings store
remains the host's integration responsibility.
