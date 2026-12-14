# Keyboard context view (rank 839)

The constructor's two input observers are explicit event entry points. They retain
pending chords, reverse the candidate keybinding order, JSON-quote keystrokes and
predicate text, distinguish matching actions from lower-precedence candidates,
and label NoAction as `(null)`. Context entries retain indentation and value
formatting. Equivalent keys are sorted. Left mouse release refreshes immediately;
right release schedules a deferred refresh after the context menu event.

The UI2 host supplies predicate evaluation and keybinding lookup from their
existing modules, operating on borrowed inputs. `Action` holds the concrete
action's type name and canonical equality payload; native adapters must preserve
the source action's `partial_eq` semantics in that payload. Keystrokes arrive
already unparsed for the current platform. The UI2 host installs the two observers
and routes their events into the view methods. The owned `RenderedView` describes
the labels, buttons, focus, scroll and match states for a UI2 renderer; there are
no GPUI or Rust UI dependencies. Native keybinding hints are provided by the host
for the two action buttons.

Focus, scrolling and subscriptions are real Arc-backed resources with required
release hooks. A rendered view retains the resources it uses, and splitting
constructs independent observers/state. Missing required host calls return an
explicit error or panic. Native event-loop integration is still an adapter
boundary, not asserted by these headless tests.

All twelve source functions are mapped, including the source's intentionally
empty item-event handler; the constructor's closures are separately implemented
and tested. This source contains no production comment tokens.
