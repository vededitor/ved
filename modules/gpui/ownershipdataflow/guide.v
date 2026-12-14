// SPDX-License-Identifier: Apache-2.0
module ownershipdataflow

import sync.arc
import ui

// In Zed's GPUI, every model or view is owned by a single top-level App.
// When a new entity or view is created (collectively, entities), the app
// owns its state, providing app services and interactions between entities.
// V UI supplies the visual elements. This executable teaching model shows
// how the same ownership/data flow is expressed in V, without Rust GPUI.
//
// Start with a CounterApp, analogous to the source application's run
// callback. Passing mut app borrows application-owned state for a call.
// The app is the gateway to services such as windows and dialogs; inserting
// an entity transfers ownership of its state to the app.
//
// mut app := CounterApp{}
// counter := app.new_counter(Counter{count: 0})
//
// new_counter returns an entity handle. A handle does not grant access to
// the counter by itself: it is an inert identifier plus a shared owner
// of the identity. This example's handle type tags the Counter at compile time.
pub struct Counter {
pub mut:
 count usize
}
pub struct CounterIdentity {
pub:
 id u64
}
pub struct CounterHandle {
 identity arc.Arc[CounterIdentity]
}
pub fn (h &CounterHandle) clone() CounterHandle { return CounterHandle{identity:h.identity.clone()} }
pub fn (h &CounterHandle) id() u64 { return h.identity.get().id }

// Like an Rc in Rust, a cloned Arc increments its reference count and
// dropping it decrements the count. Access to the actual state still
// requires an App borrow: the App is the true owner of that state.
pub struct CounterChangeEvent {
pub:
 increment usize
}
pub struct CounterContext {
mut:
 notified bool
 changes []CounterChangeEvent
}
pub fn (mut cx CounterContext) notify() { cx.notified = true }
pub fn (mut cx CounterContext) emit(event CounterChangeEvent) { cx.changes << event }

struct Entry {
 identity arc.Weak[CounterIdentity]
mut:
 counter Counter
}
enum ObservationKind { notify emit }
struct Observation {
 source arc.Weak[CounterIdentity]
 target arc.Weak[CounterIdentity]
 active arc.Atomic[bool]
 kind ObservationKind
}
pub struct Subscription implements Drop {
 active arc.Atomic[bool]
mut:
 detached bool
}
pub fn (mut s Subscription) detach() { s.detached = true }
fn (mut s Subscription) drop() {
 if !s.detached { s.active.store(false) }
 s.active.drop()
}

pub struct CounterApp {
mut:
 next_id u64
 counters map[u64]Entry
 observations []Observation
}
pub fn (mut app CounterApp) new_counter(counter Counter) CounterHandle {
 id := app.next_id
 app.next_id++
 identity := arc.new(CounterIdentity{id:id})
 app.counters[id] = Entry{identity:identity.downgrade(),counter:counter}
 return CounterHandle{identity:identity}
}
// Read through the application that owns the model, not through the Arc.
pub fn (app &CounterApp) read(handle &CounterHandle) Counter {
 return app.counters[handle.id()].counter
}

pub type UpdateCounter = fn (mut Counter, mut CounterContext)

// To update the counter, pass a handle and callback. The callback receives
// a mutable borrow of the counter plus a CounterContext tied to this entity.
// In the full app, Context wraps the App and adds entity-level services.
// In this example the context collects effects, so no mutable App borrow
// aliases the leased counter.
pub fn (mut app CounterApp) update(handle &CounterHandle, update UpdateCounter) {
 id := handle.id()
 mut counter := app.read(handle)
 mut cx := CounterContext{}
 update(mut counter,mut cx)
 app.counters[id].counter = counter
 app.deliver(id,&cx)
}

// Entity services include notifying observers of changes to state.
// For example:
// app.update(&counter, fn (mut value Counter, mut cx CounterContext) {
//     value.count++
//     cx.notify()
// })
//
// Observers can subscribe before the observed model first changes.
// A second counter observes the first and assigns twice its count.
// The subscription may be detached to survive as long as both counters;
// otherwise the owner can drop it to cancel the behavior.
fn (mut app CounterApp) register(source &CounterHandle,target &CounterHandle,kind ObservationKind) Subscription {
 active := arc.new_atomic(true)
 app.observations << Observation{source:source.identity.downgrade(),target:target.identity.downgrade(),active:active.clone(),kind:kind}
 return Subscription{active:active}
}
pub fn (mut app CounterApp) observe(source &CounterHandle,target &CounterHandle) Subscription {
 return app.register(source,target,.notify)
}
// In addition to observe/notify, subscribe/emit carries typed events.
// CounterChangeEvent is the only event type in this teaching model.
// GPUI's EventEmitter trait corresponds to accepting CounterChangeEvent
// in the typed V Context.emit method, not an untyped payload.
pub fn (mut app CounterApp) subscribe(source &CounterHandle,target &CounterHandle) Subscription {
 return app.register(source,target,.emit)
}
fn (mut app CounterApp) deliver(id u64,cx &CounterContext) {
 for i in 0 .. app.observations.len {
  observation := &app.observations[i]
  if !observation.active.load() { continue }
  source := observation.source.upgrade() or { continue }
  target := observation.target.upgrade() or { continue }
  if source.get().id != id { continue }
  target_id := target.get().id
  if observation.kind == .notify && cx.notified {
   count := app.counters[id].counter.count
   app.counters[target_id].counter.count = count * 2
  } else if observation.kind == .emit {
   for event in cx.changes {
    app.counters[target_id].counter.count += event.increment * 2
   }
  }
 }
}
pub fn (mut app CounterApp) collect_released() {
 ids := app.counters.keys()
 for id in ids {
  if alive := app.counters[id].identity.upgrade() {
   drop_owned(alive)
  } else {
   app.counters.delete(id)
  }
 }
}

// The observer callback receives mutable access to the second model and an
// entity handle to the first, whose state is read via the App. After the
// first counter notifies, the second's state follows the subscription.
pub fn observation_example() {
 mut app := CounterApp{}
 first := app.new_counter(Counter{})
 second := app.new_counter(Counter{})
 mut subscription := app.observe(&first,&second)
 subscription.detach()
 app.update(&first,fn (mut value Counter,mut cx CounterContext) {
  value.count++
  cx.notify()
 })
 assert app.read(&second).count == 2
}
// Replacing observation with a typed subscription: whenever the first
// counter increases, emit a change event carrying the magnitude. Initialize
// the second counter from the first and update it by twice the increment.
pub fn event_example() {
 mut app := CounterApp{}
 first := app.new_counter(Counter{})
 second := app.new_counter(Counter{count:app.read(&first).count * 2})
 mut subscription := app.subscribe(&first,&second)
 subscription.detach()
 app.update(&first,fn (mut value Counter,mut cx CounterContext) {
  value.count += 2
  cx.emit(CounterChangeEvent{increment:2})
  cx.notify()
 })
 assert app.read(&second).count == 4
}

// V UI rendering borrows the model from the app and creates an owned view.
pub fn render_counter(app &CounterApp,handle &CounterHandle,frame ui.Rect) ui.Element {
 counter := app.read(handle)
 return ui.label('counter-${handle.id()}',counter.count.str(),frame,ui.TextStyle{})
}
