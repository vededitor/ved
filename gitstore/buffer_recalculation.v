// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

pub struct BufferTextDiffInput implements IClone {
pub mut:
	buffer_id u64
	text      string
}

pub struct BufferEditSnapshotInput implements IClone {
pub mut:
	buffer_id u64
	plan      NativeBufferEditPlan
}

pub struct BufferLanguageInput implements IClone {
pub mut:
	language          ?string
	language_registry ?u64
}

pub struct ApplyDiffSnapshot implements IClone {
pub mut:
	diff_id                 u64
	update                  NativeDiffUpdate
	secondary_changed_range ?ByteRange
	clear_pending           bool
}

fn set_diff_buffer_language(id u64, language ?string, registry ?u64, mut cx GitContext) {
	if registry != none {
		cx.emit(HostEffect{
			kind:      'buffer.set_language_registry'
			buffer_id: id
			payload:   json2.encode(registry,
				escape_unicode: true
				time_as_unix:   true
			)
		})
	}
	cx.emit(HostEffect{
		kind:      'buffer.set_language_async'
		buffer_id: id
		payload:   json2.encode(BufferLanguageInput{ language: language, language_registry: registry },
			escape_unicode: true
			time_as_unix:   true
		)
	})
}

fn native_diff_update(id u64, buffer BufferSnapshot, base BufferSnapshot, text ?string, mut cx GitContext) u64 {
	return cx.request(HostRequest{
		kind:      'buffer_diff.update_diff'
		buffer_id: buffer.id
		payload:   json2.encode(NativeDiffUpdateInput{ diff_id: id, buffer: buffer, base_snapshot: base, base_text: text },
			escape_unicode: true
			time_as_unix:   true
		)
	})
}

fn recalc_reply(id u64, mut cx GitContext) !Pending[string] {
	reply := cx.take_reply(id) or { return Pending[string]{ request_id: id } }
	if failure := reply.failure { return error(failure) }
	if reply.cancelled { return error('native buffer recalculation canceled') }
	return Pending[string]{ request_id: id, value: reply.payload.clone() }
}

fn emit_recalc_yield(buffer_id u64, mut cx GitContext) u64 {
	return cx.request(HostRequest{ kind: 'executor.yield', buffer_id: buffer_id })
}

pub fn (mut state BufferGitState) recalculate_diffs(buffer BufferSnapshot, mut cx GitContext) {
	// Replacing the owning task cancels its previous continuation. The newest
	// generation retains the source's strong entities and captured snapshots.
	if previous := (&state).recalculation {
		cx.emit(HostEffect{ kind: 'task.cancel', id: previous.request_id, buffer_id: buffer.id })
	}
	state.recalculation_failure = none
	state.recalculation_generation++
	state.recalculating = true
	mut oids := []OidDiffRecalculation{}
	keys := state.oid_diffs.keys()
	for key in keys {
		id := state.oid_diffs[key] or { continue }
		if diff_id := diff_alive(id, cx) {
			diff := cx.diff.native_diff(diff_id) or { continue }
			oid_value := state.oid_keys[key] or { OptionalText{ present: true, value: key.clone() } }
			mut text := ?string(none)
			if oid_value.present { text = state.oid_texts[oid_value.value] or { continue } }
			oids << OidDiffRecalculation{ oid: optional_text(oid_value), diff_id: diff_id, base_buffer_id: diff.base_buffer_id, base_text: text }
		} else {
			state.oid_diffs.delete(key.clone())
			if oid_value := state.oid_keys[key] {
				if oid_value.present { state.oid_texts.delete(oid_value.value) }
			}
			state.oid_keys.delete(key)
		}
	}
	if state.staged_diff_id != none && state.staged_diff(cx) == none {
		state.staged_diff_id = none
		state.staged_index_buffer_id = none
	}
	job := DiffRecalculation{
		generation:             state.recalculation_generation
		phase:                  'index_start'
		buffer:                 buffer.clone()
		language:               (&state).language
		language_registry:      (&state).language_registry
		unstaged:               state.unstaged_diff(cx)
		staged:                 state.staged_diff(cx)
		uncommitted:            state.uncommitted_diff(cx)
		head:                   (&state).head_text
		index:                  (&state).index_text
		head_buffer:            buffer_alive((&state).head_text_buffer_id, cx)
		index_buffer:           state.index_text_buffer(cx)
		index_language_enabled: state.index_text_buffer_language_enabled
		index_changed:          state.index_changed
		head_changed:           state.head_changed
		language_changed:       state.language_changed
		previous_write_count:   state.hunk_staging_operation_count_as_of_write
		index_matches_head:     state.index_matches_head()
		oids:                   oids
	}
	if job.index_language_enabled {
		if id := (&job).index_buffer {
			set_diff_buffer_language(id, (&job).language, (&job).language_registry, mut cx)
		}
	}
	if id := (&job).head_buffer {
		set_diff_buffer_language(id, (&job).language, (&job).language_registry, mut cx)
	}
	for oid in job.oids {
		set_diff_buffer_language(oid.base_buffer_id, (&job).language, (&job).language_registry, mut cx)
	}
	state.recalculation = job.clone()
	state.advance_recalculation(mut cx) or {
		cx.emit(HostEffect{ kind: 'log.error', buffer_id: buffer.id, message: err.msg() })
		return
	}
}

// Each native update/snapshot await is explicit. The order preserves delayed
// index/head fast-forwarding: pending edits survive until the write and read
// have both quiesced, while OID diffs settle before that cancellation check.
pub fn (mut state BufferGitState) advance_recalculation(mut cx GitContext) !bool {
	return state.advance_recalculation_inner(mut cx) or {
		message := err.msg()
		state.recalculation_failure = message.clone()
		state.recalculation = none
		state.recalculating = false
		for waiter in state.recalculation_waiters {
			cx.complete(waiter, HostReply{ failure: message.clone() })
		}
		state.recalculation_waiters.clear()
		return error(message)
	}
}

fn (mut state BufferGitState) advance_recalculation_inner(mut cx GitContext) !bool {
	mut job := ((&state).recalculation or { return true }).clone()
	if job.generation != state.recalculation_generation { return true }
	for {
		match job.phase {
			'index_start' {
				if id := (&job).index_buffer {
					if (&job).unstaged != none || (&job).staged != none {
						if job.index_changed || job.language_changed {
							job.request_id = cx.request(HostRequest{
								kind:      'buffer.diff'
								buffer_id: id
								payload:   json2.encode(BufferTextDiffInput{ buffer_id: id, text: (&job).index or { '' } },
									escape_unicode: true
									time_as_unix:   true
								)
							})
							job.phase = 'index_diff'
						} else {
							job.index_snapshot = cx.buffer(id)
							job.phase = 'unstaged'
						}
					} else {
						job.phase = 'unstaged'
					}
				} else {
					job.phase = 'unstaged'
				}
			}
			'index_diff' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				payload := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				plan := json2.decode[NativeBufferEditPlan](payload)!
				id := (&job).index_buffer or { return error('index buffer missing during recalculation') }
				job.request_id = cx.request(HostRequest{
					kind:      'buffer.snapshot_with_edits'
					buffer_id: id
					payload:   json2.encode(BufferEditSnapshotInput{ buffer_id: id, plan: plan },
						escape_unicode: true
						time_as_unix:   true
					)
				})
				job.phase = 'index_snapshot'
			}
			'index_snapshot' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				payload := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				edited := json2.decode[NativeEditedBuffer](payload)!
				job.index_snapshot = edited.snapshot.clone()
				job.edited_index = edited
				job.phase = 'unstaged'
			}
			'unstaged' {
				if diff := (&job).unstaged {
					if base := (&job).index_snapshot {
						job.request_id = native_diff_update(diff, job.buffer.clone(), base, (&job).index, mut cx)
						job.phase = 'unstaged_reply'
						continue
					}
				}
				job.request_id = emit_recalc_yield(job.buffer.id, mut cx)
				job.phase = 'before_head'
			}
			'unstaged_reply' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				payload := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				job.unstaged_update = json2.decode[NativeDiffUpdate](payload)!
				job.request_id = emit_recalc_yield(job.buffer.id, mut cx)
				job.phase = 'before_head'
			}
			'before_head' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				_ := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				job.phase = 'head_start'
			}
			'head_start' {
				if id := (&job).head_buffer {
					if (&job).staged != none || (&job).uncommitted != none {
						if job.head_changed || job.language_changed {
							job.request_id = cx.request(HostRequest{
								kind:      'buffer.diff'
								buffer_id: id
								payload:   json2.encode(BufferTextDiffInput{ buffer_id: id, text: (&job).head or { '' } },
									escape_unicode: true
									time_as_unix:   true
								)
							})
							job.phase = 'head_diff'
						} else {
							job.head_snapshot = cx.buffer(id)
							job.phase = 'staged'
						}
					} else {
						job.phase = 'staged'
					}
				} else {
					job.phase = 'staged'
				}
			}
			'head_diff' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				payload := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				plan := json2.decode[NativeBufferEditPlan](payload)!
				id := (&job).head_buffer or { return error('head buffer missing during recalculation') }
				job.request_id = cx.request(HostRequest{
					kind:      'buffer.snapshot_with_edits'
					buffer_id: id
					payload:   json2.encode(BufferEditSnapshotInput{ buffer_id: id, plan: plan },
						escape_unicode: true
						time_as_unix:   true
					)
				})
				job.phase = 'head_snapshot'
			}
			'head_snapshot' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				payload := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				edited := json2.decode[NativeEditedBuffer](payload)!
				job.head_snapshot = edited.snapshot.clone()
				job.edited_head = edited
				job.phase = 'staged'
			}
			'staged' {
				if diff := (&job).staged {
					if index := (&job).index_snapshot {
						if head := (&job).head_snapshot {
							job.request_id = native_diff_update(diff, index, head, (&job).head, mut cx)
							job.phase = 'staged_reply'
							continue
						}
					}
				}
				job.phase = 'uncommitted'
			}
			'staged_reply' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				payload := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				job.staged_update = json2.decode[NativeDiffUpdate](payload)!
				job.phase = 'uncommitted'
			}
			'uncommitted' {
				if diff := (&job).uncommitted {
					if head := (&job).head_snapshot {
						if job.index_matches_head {
							if update := (&job).unstaged_update {
								mut shared_update := update.clone()
								shared_update.base_snapshot = head.clone()
								shared_update.base_text_exists = (&job).head != none
								job.uncommitted_update = shared_update
							}
						}
						if job.uncommitted_update == none {
							job.request_id = native_diff_update(diff, job.buffer.clone(), head, (&job).head, mut cx)
							job.phase = 'uncommitted_reply'
							continue
						}
					}
				}
				job.request_id = emit_recalc_yield(job.buffer.id, mut cx)
				job.phase = 'before_oids'
			}
			'uncommitted_reply' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				payload := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				job.uncommitted_update = json2.decode[NativeDiffUpdate](payload)!
				job.request_id = emit_recalc_yield(job.buffer.id, mut cx)
				job.phase = 'before_oids'
			}
			'before_oids', 'after_oid' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				_ := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				job.phase = 'oid'
			}
			'oid' {
				if job.oid_index >= job.oids.len {
					job.phase = 'apply'
					continue
				}
				oid := job.oids[job.oid_index].clone()
				base := cx.buffer(oid.base_buffer_id) or { return error('OID base buffer released') }
				job.request_id = native_diff_update(oid.diff_id, job.buffer.clone(), base, oid.base_text, mut cx)
				job.phase = 'oid_reply'
			}
			'oid_reply' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				payload := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				update := json2.decode[NativeDiffUpdate](payload)!
				apply_native_diff_snapshot(job.oids[job.oid_index].diff_id, update, none, false, mut cx)
				job.oid_index++
				job.request_id = emit_recalc_yield(job.buffer.id, mut cx)
				job.phase = 'after_oid'
			}
			'apply' {
				// The write count captured at start must have caught up to all user
				// hunk actions. Otherwise preserve I0 and optimistic pending state.
				if state.hunk_staging_operation_count > job.previous_write_count {
					state.recalculating = false
					state.recalculation = none
					cx.emit(HostEffect{ kind: 'log.debug', buffer_id: job.buffer.id, message: 'aborting recalculating diffs due to subsequent hunk operations' })
					return true
				}
				state.clear_pending_index_edits()
				if diff := (&job).staged {
					if update := (&job).staged_update {
						if edited := (&job).edited_index {
							if id := (&job).index_buffer {
								fast_forward_diff_buffer(id, edited, mut cx)
							}
							job.edited_index = none
						}
						if edited := (&job).edited_head {
							if id := (&job).head_buffer {
								fast_forward_diff_buffer(id, edited, mut cx)
							}
							job.edited_head = none
						}
						apply_native_diff_snapshot(diff, update, none, true, mut cx)
					}
				}
				mut unstaged_range := ?ByteRange(none)
				if diff := (&job).unstaged {
					if update := (&job).unstaged_update {
						if edited := (&job).edited_index {
							if id := (&job).index_buffer {
								fast_forward_diff_buffer(id, edited, mut cx)
							}
							job.edited_index = none
						}
						unstaged_range = update.changed_range
						apply_native_diff_snapshot(diff, update, none, true, mut cx)
					}
				}
				if diff := (&job).uncommitted {
					if update := (&job).uncommitted_update {
						if edited := (&job).edited_head {
							if id := (&job).head_buffer {
								fast_forward_diff_buffer(id, edited, mut cx)
							}
							job.edited_head = none
						}
						apply_native_diff_snapshot(diff, update, unstaged_range, true, mut cx)
					}
				}
				job.request_id = emit_recalc_yield(job.buffer.id, mut cx)
				job.phase = 'settled'
			}
			'settled' {
				reply_value := recalc_reply(job.request_id, mut cx)!
				_ := reply_value.value or {
					state.recalculation = job.clone()
					return false
				}
				state.index_changed = false
				state.head_changed = false
				state.language_changed = false
				state.recalculating = false
				state.recalculation = none
				return true
			}
			else { return error('unknown buffer recalculation phase ${job.phase}') }
		}
	}
	return false
}

fn fast_forward_diff_buffer(id u64, edited NativeEditedBuffer, mut cx GitContext) {
	cx.buffers[id] = edited.snapshot.clone()
	cx.emit(HostEffect{
		kind:      'buffer.fast_forward'
		buffer_id: id
		payload:   json2.encode(edited,
			escape_unicode: true
			time_as_unix:   true
		)
	})
}

fn apply_native_diff_snapshot(id u64, update NativeDiffUpdate, secondary ?ByteRange, clear_pending bool, mut cx GitContext) {
	if mut diff := cx.diff.native_diff(id) {
		diff.snapshot_id = update.snapshot_id
		diff.snapshot_payload = update.snapshot_payload.clone()
		diff.base_text_exists = update.base_text_exists
		diff.base_text = if update.base_text_exists {
			?string(update.base_snapshot.text.clone())
		} else {
			none
		}
		if clear_pending { diff.pending_hunks.clear() }
		cx.diff.diffs[id] = diff.clone()
	}
	cx.emit(HostEffect{
		kind:    if clear_pending {
			'buffer_diff.set_snapshot_with_secondary'
		} else {
			'buffer_diff.set_snapshot'
		}
		payload: json2.encode(ApplyDiffSnapshot{ diff_id: id, update: update, secondary_changed_range: secondary, clear_pending: clear_pending },
			escape_unicode: true
			time_as_unix:   true
		)
	})
}
