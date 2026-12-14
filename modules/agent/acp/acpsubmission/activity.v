// SPDX-License-Identifier: GPL-3.0-or-later
module acpsubmission

import time
import log

pub enum ForegroundActivity {
 unconfirmed
 idle
 running
 requires_action
 /// The agent reported that it cannot currently determine foreground activity.
 /// Earlier activity is no longer confirmed, but its work has not ended either.
 unknown
}
pub fn (phase ForegroundActivity) is_active() bool {return phase in [.running,.requires_action]}
pub enum StateUpdateKind { idle requires_action unknown running }
pub struct StateUpdate implements IClone {pub: kind StateUpdateKind details string}
pub interface Clock {now_ns() i64}
pub struct MonotonicClock {}
pub fn (clock MonotonicClock) now_ns() i64 {return time.sys_mono_now()}
pub struct SessionActivity {
 clock Clock
mut:
 state_values []StateUpdate
 generation_value u64
 /// Whether the current generation's work has started and not yet been confirmed
 /// idle. Unlike the phase, this stays set while activity is `Unknown`.
 in_progress_value bool
 started ?i64
 elapsed ?i64
 first_entry int
 cancel_waiters []SignalSender
 closed bool
}
pub fn default_activity() SessionActivity {return activity_with_clock(MonotonicClock{})}
pub fn activity_with_clock(clock Clock) SessionActivity {return SessionActivity{clock:clock,state_values:[StateUpdate{kind:.idle}]}}
pub fn (activity &'a SessionActivity) state['a]() ?&'a StateUpdate {if activity.state_values.len>0 {return &activity.state_values[0]};return none}
pub fn (mut activity SessionActivity) mark_unconfirmed() {activity.state_values.clear()}
pub fn (activity &SessionActivity) phase() ForegroundActivity {
 if activity.state_values.len==0 {return .unconfirmed}
 return match activity.state_values[0].kind {.idle {.idle} .requires_action {.requires_action} .unknown {.unknown} .running {.running}}
}
pub fn (activity &SessionActivity) generation() u64 {return activity.generation_value}
pub fn (activity &SessionActivity) in_progress() bool {return activity.in_progress_value}
pub fn (activity &SessionActivity) started_at() ?i64 {return activity.started}
pub fn (activity &SessionActivity) duration() ?i64 {
 if activity.in_progress_value {if started:=activity.started {return activity.clock.now_ns()-started};return none}
 return activity.elapsed
}
pub fn (activity &SessionActivity) first_entry_index() int {return activity.first_entry}
pub fn (mut activity SessionActivity) update(state StateUpdate,first_entry_index int) {
 activity.state_values.clear()
 activity.state_values << state
 current:=activity.phase()
 if !activity.in_progress_value && current.is_active() {
  activity.in_progress_value=true
  activity.generation_value++
  activity.started=activity.clock.now_ns()
  activity.elapsed=none
  activity.first_entry=first_entry_index
 } else if activity.in_progress_value && current==.idle {
  activity.in_progress_value=false
  activity.elapsed=if started:=activity.started {activity.clock.now_ns()-started} else {none}
 }
 if current==.idle {activity.complete_cancel_waiters()}
}
pub fn (mut activity SessionActivity) complete_cancel_waiters() {
 for activity.cancel_waiters.len>0 {
  waiter:=activity.cancel_waiters.pop_left()
  if !waiter.send(true) {log.debug('Foreground cancellation observer was dropped')}
 }
}
pub fn (mut activity SessionActivity) finish_close() {activity.closed=true;activity.complete_cancel_waiters()}
pub fn (activity &SessionActivity) ensure_observable() ! {if activity.closed {return error('Session closed or agent connection lost before cancellation was confirmed')}}
pub fn (activity &SessionActivity) observation_closed() bool {return activity.closed}
pub fn (mut activity SessionActivity) close_observation() {activity.closed=true;activity.cancel_waiters.clear()}
pub struct IdleWait {pub: receiver ?SignalReceiver}
pub fn (mut activity SessionActivity) wait_for_idle() !IdleWait {
 activity.ensure_observable()!
 if activity.phase()==.idle {return IdleWait{}}
 sender,receiver:=signal_channel()
 activity.cancel_waiters << sender
 return IdleWait{receiver:receiver}
}
// Borrow the optional receiver instead of copying a one-shot endpoint.
pub fn (wait &IdleWait) status() ?SignalStatus {if receiver:=wait.receiver {return receiver.status()};return none}
