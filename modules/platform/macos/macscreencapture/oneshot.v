module macscreencapture

import sync
import sync.arc

// futures::oneshot is a missing sibling dependency. Its V replacement owns the
// pending result in shared state, never in a channel's untraced byte buffer.
// A single receiver and all cloned callback senders keep this state alive.
struct MutexOwner implements Drop {
mut:
 inner &sync.Mutex
}
fn (mut mutex MutexOwner) drop() { mutex.inner.destroy(); unsafe { free(mutex.inner) } }
struct SemaphoreOwner implements Drop {
mut:
 inner &sync.Semaphore
}
fn (mut sem SemaphoreOwner) drop() { sem.inner.destroy(); unsafe { free(sem.inner) } }
struct OneShotState[T] {
mut:
 mutex MutexOwner
 ready SemaphoreOwner
 receiver_open bool = true
 senders int = 1
 completed bool
 payload []T
}
struct OneShotSender[T] implements Drop {
 state arc.Arc[OneShotState[T]]
mut:
 released bool
}
struct OneShotReceiver[T] implements Drop {
 state arc.Arc[OneShotState[T]]
mut:
 released bool
}
fn new_oneshot[T]() (OneShotSender[T],OneShotReceiver[T]) {
 state:=arc.new(OneShotState[T]{mutex:MutexOwner{inner:sync.new_mutex()},ready:SemaphoreOwner{inner:sync.new_semaphore()}})
 return OneShotSender[T]{state:state.clone()},OneShotReceiver[T]{state:state}
}
fn (sender &OneShotSender[T]) clone() OneShotSender[T] {
 mut state:=unsafe {sender.state.get()}
 state.mutex.inner.lock()
 state.senders++
 state.mutex.inner.unlock()
 return OneShotSender[T]{state:sender.state.clone()}
}
fn (sender &OneShotSender[T]) send(value T) {
 // A failed send owns and destroys its result, exactly like the ignored Err(T)
 // from Rust's sender.send(). Destruction runs outside the state mutex.
 mut abandoned:=[]T{}
 abandoned << value
 mut state:=unsafe {sender.state.get()}
 state.mutex.inner.lock()
 if !state.completed {
  state.completed=true
  if state.receiver_open {state.payload << abandoned.pop()}
  state.ready.inner.post()
 }
 state.mutex.inner.unlock()
 abandoned.clear()
 unsafe {abandoned.free()}
}
fn (mut sender OneShotSender[T]) drop() {
 if sender.released {return}
 sender.released=true
 mut state:=unsafe {sender.state.get()}
 state.mutex.inner.lock()
 state.senders--
 if state.senders==0 && !state.completed {
  state.completed=true
  state.ready.inner.post()
 }
 state.mutex.inner.unlock()
 sender.state.drop()
}
fn (receiver OneShotReceiver[T]) receive() !T {
 mut owner:=receiver
 defer {owner.drop()}
 mut state:=unsafe {owner.state.get()}
 state.ready.inner.wait()
 state.mutex.inner.lock()
 state.receiver_open=false
 if state.payload.len==0 {
  state.mutex.inner.unlock()
  return error('screen capture request canceled')
 }
 result:=state.payload.pop()
 state.mutex.inner.unlock()
 return result
}
fn (mut receiver OneShotReceiver[T]) drop() {
 if receiver.released {return}
 receiver.released=true
 mut abandoned:=[]T{}
 mut state:=unsafe {receiver.state.get()}
 state.mutex.inner.lock()
 state.receiver_open=false
 if state.payload.len>0 {abandoned << state.payload.pop()}
 if !state.completed {
  state.completed=true
  state.ready.inner.post()
 }
 state.mutex.inner.unlock()
 abandoned.clear()
 unsafe {abandoned.free()}
 receiver.state.drop()
}
