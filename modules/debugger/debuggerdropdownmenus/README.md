# Debugger dropdown ownership port

This module translates all five production functions in rank 848. The source
has no production comments. Session and thread menus are complete typed render
plans, with native debugger-session, running-state, context-menu, and panel
operations supplied through `Host`.

Session construction preserves compact-child substitution, its additional
iterator advance, first-known parent depths, late labels/status, truncation,
loading rotation, terminated styling, hover close buttons, and menu cancellation.
Activation closures retain their leaf session strongly. Independently owned
`SessionRenderTarget` closures retain weak ancestors and a weak leaf; a missing
ancestor or leaf produces an empty row. A renderer can outlive the activation
closure without retaining any session. Panel and menu
callbacks upgrade weak targets only for the duration of the callback.

Thread menus preserve selected-thread lookup, empty-name fallback, original
order, distinct trigger/entry truncation limits, terminated disabling, and the
strong running-state capture needed by selection callbacks.

Active/running session arguments are consumed owning arrays of zero or one
entity, representing Rust's owned Options. Native handles use Arc/Weak and
explicit destruction of nested collections. The current V backend omitted
cleanup of the temporary session-entry array in the result-producing helper;
an explicit deferred `drop_owned` covers success and error exits. Callback
upgrades are also explicitly released. Tests verify exact strong counts,
orphaned ancestors and leaves, cleanup after partial upgrades, retired panel
callbacks, delayed thread selection, and native release counts after callbacks
and menus disappear.
