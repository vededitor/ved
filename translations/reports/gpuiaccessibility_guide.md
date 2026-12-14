# Accessibility in GPUI: V examples

Accessibility includes sufficient contrast, optional animation and adjustable
text sizes. This guide focuses on **programmatic accessibility**: exposing UI
state and responding to actions from screen readers, Braille displays and other
assistive technology. GPUI uses AccessKit for this purpose. Native attachment is
an adapter; the examples below use the executable `gpuiaccessibility` teaching
types so they can be checked with `v -ownership`.

## Element identity

An element may have an ID. Its global ID combines its own ID with every
identified ancestor; ancestors without IDs add no component. Such an ancestor
also has no global ID of its own. IDs must be unique within a frame.

```v
import gpuiaccessibility as a11y

inner := a11y.div('inner-id'.to_owned(), .label, []a11y.Element{})
middle := a11y.div(none, none, [inner])
outer := a11y.div('outer-id'.to_owned(), .button, [middle])
nodes := a11y.accessible_nodes(&outer) or { panic(err) }
assert nodes[1].global_id == ['outer-id', 'inner-id']
```

Moving each child into its parent transfers ownership. The tree walk borrows
the root. Elements also need an accessibility role to be reported. A button,
label and table have different roles, describing their meaning to assistive
technology. The same global ID across frames identifies the same logical node.
Changing a child from `id-1` to `id-2` means removing one node and adding another,
even when its text is unchanged. Unnecessary identity changes can cause
disorienting announcements. Omit the role when a node should not be reported.

## Text and source locations

GPUI's Rust `text!` macro derives its ID from the macro invocation's source
location. The V teaching adapter makes that location explicit with `text_at`;
a native text macro adapter should pass the caller's file, line and column.

```v
file := 'example.v'
a := a11y.text_at(&file, 10, 1, 'a'.to_owned())
b := a11y.text_at(&file, 11, 1, 'b'.to_owned())
assert a.id != b.id
```

Repeated calls to a helper containing one text invocation use the same
source-derived ID. A loop that creates three texts at one invocation therefore
creates duplicate global IDs under the same parent. In native release builds
some duplicate nodes may be silently dropped. Set an explicit item ID:

```v
file := 'example.v'
mut children := []a11y.Element{}
for index, todo in ['eat lunch', 'drink water', 'go to gym'] {
    children << a11y.text_at(&file, 30, 1, todo.clone()).with_id(index.str())
}
list := a11y.div('todo-list'.to_owned(), .document, children)
```

Alternatively, wrap every text in an identified parent. The parent contributes
its ID to the global path, so the text invocation can retain its source-derived
ID. `inaccessible_text` creates text without an ID. A custom button can use it
when the parent already exposes the text as its accessibility label, avoiding a
duplicate announcement.

## Actions

Assistive technology sends an action to a specific accessible node. These
AccessKit actions are separate from GPUI's application action trait. Register a
handler for each supported action. A slider's increment handler changes its
position and notifies the UI:

```v
mut state := a11y.ExampleState{}
handler := a11y.slider_handler()
assert handler.dispatch(.increment, mut state)
assert state.position == 1 && state.notifications == 1
```

The handler owns its captured payload, and the invocation borrows the mutable
state for the duration of the call. Native `on_click` registration also exposes
an accessible Click action that calls the same click handler.

## Synthetic children

A custom element may expose several accessible nodes. A text editor, for
example, has a TextInput parent with TextRun children. Build synthetic children
after prepaint so they can use the visibility and layout state from that phase.
Each run owns its text and records the UTF-8 byte length of each Unicode scalar:

```v
tree := a11y.synthetic_text('aé🦀'.to_owned(), 2)
assert tree.children[0].character_lengths == [u8(1), 2, 4]
assert tree.selection.anchor == tree.selection.focus
```

The native adapter allocates the synthetic child ID through the subtree
builder, inserts the TextRun, then sets the parent selection to a caret pointing
at that run and its character index. It can also modify the parent node through
the subtree builder. The teaching model uses child ID `0` for this one-child
example; native IDs are scoped to their parent.

## Further reading

The upstream guide points to [AccessKit](https://accesskit.dev/),
[MDN WAI-ARIA basics](https://developer.mozilla.org/en-US/docs/Learn_web_development/Core/Accessibility/WAI-ARIA_basics)
and the [W3C ARIA Authoring Practices Guide](https://www.w3.org/WAI/ARIA/apg/).
Accessible interface design needs the same care as other UI design. GPUI
resembles web APIs but does not necessarily behave exactly like a browser with
the same attributes.
