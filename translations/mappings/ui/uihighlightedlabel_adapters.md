# Highlighted label boundaries

The rank 857 port implements all thirty functions and retains eleven comments.
Constructors and builders consume their inputs. Text and index views explicitly
borrow Arc-backed label storage; both moved-value and escaping-reference
fixtures are rejected by the current ownership checker.

UTF-8 boundary checks, range expansion, ordered highlight grouping, control
character replacement and offset remapping are implemented in V. Rendering
consumes the label and owns the output, including the full gpuistyle.TextStyle
and HighlightStyle records. Only the color requested by the source is changed.
Tests exercise non-color fields and output survival after input scopes end.

The existing uilabel base-style API supplies ordered native style operations.
GPUI text drawing, theme lookup and preview presentation remain typed host
boundaries. The port preserves all nine preview examples and emits exact byte
ranges and owned render data for that integration.
