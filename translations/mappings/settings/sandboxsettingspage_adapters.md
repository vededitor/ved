# Sandbox settings page translation

`sandboxsettingspage` translates the complete rank-624 production source:
user-level switches, literal host/path rows, validation messages, list operations,
lexical path normalization, minimal subtree insertion and render conditions.
The source's original comments and warning/help copy are retained.

The existing `proxyallowlist` parser performs IDNA/domain canonicalization and
provides typed errors. The existing `utilpaths` implementation supplies platform
path equality, component prefix matching and lexical normalization. Requested
paths remain the row/edit/removal keys; resolved canonical values survive on
unmodified entries, while a hand-authored replacement intentionally has none.

Rows own their original string captures and hold real Weak window tokens. Host
validation only updates a live matching window; path persistence and subsequent
weak notification preserve the source order. `PermissionUpdate` is a consumed
owned command corresponding to the original owning settings-file closure.
Window identity queries consume each temporary upgraded Arc, while the supplied
window remains the callback's owner. Reference-count tests cover successful
host/path edits, validation failure and row deletion.

`SettingsStore`, `Page`, `ListSection`, and `InputRow` are typed boundaries for
native settings persistence and UI services. This adapter updates the raw user
settings model and counts persistence requests; the host must serialize it using
its settings writer and refresh compiled permissions. It must also render the
specified toggles, lists, confirmation/clear/delete actions, warning banner and
documentation link. View records retain the original spacing, typography, icon,
border and scroll declarations; the renderer supplies the theme's border color
and native scroll handle. `SwitchControl.change`, the validation-dismiss action,
and `Page.open_docs` preserve the local callbacks, with URL opening delegated to
the typed `DocumentationHost`. These functions do not launch or modify OS sandboxes.
