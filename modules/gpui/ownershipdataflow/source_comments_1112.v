module ownershipdataflow

// Source-comment reference for rank 1112.
// Upstream: crates/gpui/src/_ownership_and_data_flow.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L1: In GPUI, every model or view in the application is actually owned by a single top-level object called the `App`. When a new entity or view is created (referred to collectively as _entities_), the application is given ownership of their state to enable their participation in a variety of app services and interaction with other entities.
// L2:
// L3: To illustrate, consider the trivial app below. We start the app by calling `run` with a callback, which is passed a reference to the `App` that owns all the state for the application. This `App` is our gateway to all application-level services, such as opening windows, presenting dialogs, etc. It also has an `insert_entity` method, which is called below to create an entity and give ownership of it to the application.
// L4:
// L5: ```no_run
// L6: # use gpui::{App, AppContext, Application, Entity};
// L7: # struct Counter {
// L8: #     count: usize,
// L9: # }
// L10: gpui_platform::application().run(|cx: &mut App| {
// L11:     let _counter: Entity<Counter> = cx.new(|_cx| Counter { count: 0 });
// L12:     // ...
// L13: });
// L14: ```
// L15:
// L16: The call to `new_entity` returns an _entity handle_, which carries a type parameter based on the type of object it references. By itself, this `Entity<Counter>` handle doesn't provide access to the entity's state. It's merely an inert identifier plus a compile-time type tag, and it maintains a reference counted pointer to the underlying `Counter` object that is owned by the app.
// L17:
// L18: Much like an `Rc` from the Rust standard library, this reference count is incremented when the handle is cloned and decremented when it is dropped to enable shared ownership over the underlying model, but unlike an `Rc` it only provides access to the model's state when a reference to an `App` is available. The handle doesn't truly _own_ the state, but it can be used to access the state from its true owner, the `App`. Stripping away some of the setup code for brevity:
// L19:
// L20: ```no_run
// L21: # use gpui::{App, AppContext, Application, Context, Entity};
// L22: # struct Counter {
// L23: #     count: usize,
// L24: # }
// L25: gpui_platform::application().run(|cx: &mut App| {
// L26:     let counter: Entity<Counter> = cx.new(|_cx| Counter { count: 0 });
// L27:     // Call `update` to access the model's state.
// L28:     counter.update(cx, |counter: &mut Counter, _cx: &mut Context<Counter>| {
// L29:         counter.count += 1;
// L30:     });
// L31: });
// L32: ```
// L33:
// L34: To update the counter, we call `update` on the handle, passing the context reference and a callback. The callback is yielded a mutable reference to the counter, which can be used to manipulate state.
// L35:
// L36: The callback is also provided a second `Context<Counter>` reference. This reference is similar to the `App` reference provided to the `run` callback. A `Context` is actually a wrapper around the `App`, including some additional data to indicate which particular entity it is tied to; in this case the counter.
// L37:
// L38: In addition to the application-level services provided by `App`, a `Context` provides access to entity-level services. For example, it can be used it to inform observers of this entity that its state has changed. Let's add that to our example, by calling `cx.notify()`.
// L39:
// L40: ```no_run
// L41: # use gpui::{App, AppContext, Application, Entity};
// L42: # struct Counter {
// L43: #     count: usize,
// L44: # }
// L45: gpui_platform::application().run(|cx: &mut App| {
// L46:     let counter: Entity<Counter> = cx.new(|_cx| Counter { count: 0 });
// L47:     counter.update(cx, |counter, cx| {
// L48:         counter.count += 1;
// L49:         cx.notify(); // Notify observers
// L50:     });
// L51: });
// L52: ```
// L53:
// L54: Next, these notifications need to be observed and reacted to. Before updating the counter, we'll construct a second counter that observes it. Whenever the first counter changes, twice its count is assigned to the second counter. Note how `observe` is called on the `Context` belonging to our second counter to arrange for it to be notified whenever the first counter notifies. The call to `observe` returns a `Subscription`, which is `detach`ed to preserve this behavior for as long as both counters exist. We could also store this subscription and drop it at a time of our choosing to cancel this behavior.
// L55:
// L56: The `observe` callback is passed a mutable reference to the observer and a _handle_ to the observed counter, whose state we access with the `read` method.
// L57:
// L58: ```no_run
// L59:  # use gpui::{App, AppContext, Application, Entity, prelude::*};
// L60:  # struct Counter {
// L61:  #     count: usize,
// L62:  # }
// L63:  gpui_platform::application().run(|cx: &mut App| {
// L64:      let first_counter: Entity<Counter> = cx.new(|_cx| Counter { count: 0 });
// L65:
// L66:      let second_counter = cx.new(|cx: &mut Context<Counter>| {
// L67:          // Note we can set up the callback before the Counter is even created!
// L68:          cx.observe(
// L69:              &first_counter,
// L70:              |second: &mut Counter, first: Entity<Counter>, cx| {
// L71:                  second.count = first.read(cx).count * 2;
// L72:              },
// L73:          )
// L74:          .detach();
// L75:
// L76:          Counter { count: 0 }
// L77:      });
// L78:
// L79:      first_counter.update(cx, |counter, cx| {
// L80:          counter.count += 1;
// L81:          cx.notify();
// L82:      });
// L83:
// L84:      assert_eq!(second_counter.read(cx).count, 2);
// L85:  });
// L86: ```
// L87:
// L88: After updating the first counter, it can be noted that the observing counter's state is maintained according to our subscription.
// L89:
// L90: In addition to `observe` and `notify`, which indicate that an entity's state has changed, GPUI also offers `subscribe` and `emit`, which enables entities to emit typed events. To opt into this system, the emitting object must implement the `EventEmitter` trait.
// L91:
// L92: Let's introduce a new event type called `CounterChangeEvent`, then indicate that `Counter` can emit this type of event:
// L93:
// L94: ```no_run
// L95: use gpui::EventEmitter;
// L96: # struct Counter {
// L97: #     count: usize,
// L98: # }
// L99: struct CounterChangeEvent {
// L100:     increment: usize,
// L101: }
// L102:
// L103: impl EventEmitter<CounterChangeEvent> for Counter {}
// L104: ```
// L105:
// L106: Next, the example should be updated, replacing the observation with a subscription. Whenever the counter is incremented, a `Change` event is emitted to indicate the magnitude of the increase.
// L107:
// L108: ```no_run
// L109: # use gpui::{App, AppContext, Application, Context, Entity, EventEmitter};
// L110: # struct Counter {
// L111: #     count: usize,
// L112: # }
// L113: # struct CounterChangeEvent {
// L114: #     increment: usize,
// L115: # }
// L116: # impl EventEmitter<CounterChangeEvent> for Counter {}
// L117: gpui_platform::application().run(|cx: &mut App| {
// L118:     let first_counter: Entity<Counter> = cx.new(|_cx| Counter { count: 0 });
// L119:
// L120:     let second_counter = cx.new(|cx: &mut Context<Counter>| {
// L121:         // Note we can set up the callback before the Counter is even created!
// L122:         cx.subscribe(&first_counter, |second: &mut Counter, _first: Entity<Counter>, event, _cx| {
// L123:             second.count += event.increment * 2;
// L124:         })
// L125:         .detach();
// L126:
// L127:         Counter {
// L128:             count: first_counter.read(cx).count * 2,
// L129:         }
// L130:     });
// L131:
// L132:     first_counter.update(cx, |first, cx| {
// L133:         first.count += 2;
// L134:         cx.emit(CounterChangeEvent { increment: 2 });
// L135:         cx.notify();
// L136:     });
// L137:
// L138:     assert_eq!(second_counter.read(cx).count, 4);
// L139: });
// L140: ```
