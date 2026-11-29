// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn reload_optional_text(value &OptionalText) ?string {
	if value.present { return value.value.clone() }
	return none
}

fn reload_change(buffer &ReloadBufferState, texts []OptionalText) ?DiffBasesChange {
	index := reload_optional_text(&texts[0])
	head := reload_optional_text(&texts[1])
	index_changed := if current := buffer.current_index {
		reload_optional_text(&current) != index
	} else {
		false
	}
	head_changed := if current := buffer.current_head {
		reload_optional_text(&current) != head
	} else {
		false
	}
	if index_changed && head_changed {
		if index == head { return DiffBasesChange{ kind: .set_both, head: head, index: index } }
		return DiffBasesChange{ kind: .set_each, head: head, index: index }
	}
	if index_changed { return DiffBasesChange{ kind: .set_index, index: index } }
	if head_changed { return DiffBasesChange{ kind: .set_head, head: head } }
	return none
}

fn reload_raw_text(buffer &ReloadBufferState, group &RevisionGroupResult, slot int) OptionalBytes {
	if buffer.is_symlink { return OptionalBytes{} }
	if slot == 0 {
		if buffer.current_index == none || group.values.len == 0 { return OptionalBytes{} }
		return group.values[0].clone()
	}
	if buffer.current_head == none { return OptionalBytes{} }
	i := if buffer.current_index != none { 1 } else { 0 }
	if i >= group.values.len { return OptionalBytes{} }
	return group.values[i].clone()
}

fn (mut repo Repository) advance_reload_diff_bases(id u64, mut cx GitContext) {
	mut op := repo.operation_snapshot(id) or { return }
	if op.phase == 'start' {
		if !repo.state.ready { return }
		if repo.state.kind != .local {
			cx.emit(HostEffect{ kind: 'log.error', message: 'tried to recompute diffs for a non-local repository' })
			repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
			return
		}
		if !repo.store_alive {
			repo.finish_repository_operation(id, RepositoryResult{}, 'git store was dropped', false, mut cx)
			return
		}
		op.waits = [repo.store_request('reload_diff_bases_prepare', &op, mut cx)]
		op.phase = 'reload_prepare'
		repo.operations[id] = op.clone()
		return
	}
	if op.phase == 'reload_prepare' {
		reply := cx.take_reply(op.waits[0]) or { return }
		result := repo_reply_result(reply) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		buffers := json2.decode[[]ReloadBufferState](result.payload) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		mut groups := [][]string{}
		for buffer in buffers {
			mut revisions := []string{}
			if buffer.current_index != none && !buffer.is_symlink {
				revisions << ':' + buffer.repo_path
			}
			if buffer.current_head != none && !buffer.is_symlink {
				revisions << 'HEAD:' + buffer.repo_path
			}
			groups << revisions
		}
		op.reload = RepositoryReload{ buffers: buffers }
		state := repository_captured_state(op.state_key, &repo.state, mut cx) or { return }
		op.waits = [load_revision_groups_for_state(repo.snapshot_data.id, &state, groups, mut cx)]
		op.phase = 'reload_revisions'
		repo.operations[id] = op.clone()
		return
	}
	if op.phase == 'reload_revisions' {
		pending := finish_revision_groups(op.waits[0], mut cx) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		loaded := pending.value or { return }
		mut reload := (&op).reload or { return }
		reload.loaded = loaded.groups.clone()
		op.reload = reload
		op.phase = 'reload_decode'
		repo.operations[id] = op.clone()
	}
	if op.phase == 'reload_decode' {
		mut reload := (&op).reload or { return }
		for reload.position < reload.buffers.len && reload.position < reload.loaded.len {
			buffer := reload.buffers[reload.position].clone()
			group := reload.loaded[reload.position].clone()
			// A group that fails to load leaves that buffer's existing bases.
			if failure := group.failure {
				cx.emit(HostEffect{ kind: 'log.error', message: failure.clone() })
				reload.changes << BufferDiffBasesUpdate{ buffer_id: buffer.buffer.id }
				reload.position++
				reload.slot = 0
				reload.texts.clear()
				continue
			}
			for reload.slot < 2 {
				if reload.decode_id != 0 {
					pending := finish_decode_git_text(reload.decode_id, mut cx) or {
						cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
						reload.texts << OptionalText{}
						reload.decode_id = 0
						reload.slot++
						continue
					}
					if value := pending.value {
						reload.texts << OptionalText{ present: true, value: value.clone() }
						reload.decode_id = 0
						reload.slot++
						continue
					}
					op.reload = reload
					repo.operations[id] = op.clone()
					return
				}
				raw := reload_raw_text(&buffer, &group, reload.slot)
				if !raw.present {
					reload.texts << OptionalText{}
					reload.slot++
					continue
				}
				pending := request_git_text(raw.value.clone(), mut cx) or {
					cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
					reload.texts << OptionalText{}
					reload.slot++
					continue
				}
				if value := pending.value {
					reload.texts << OptionalText{ present: true, value: value.clone() }
					reload.slot++
					continue
				}
				reload.decode_id = pending.request_id
				op.reload = reload
				repo.operations[id] = op.clone()
				return
			}
			reload.changes << BufferDiffBasesUpdate{ buffer_id: buffer.buffer.id, change: reload_change(&buffer, reload.texts.clone()) }
			reload.position++
			reload.slot = 0
			reload.texts.clear()
		}
		op.request.payload = json2.encode(reload.changes.clone(),
			escape_unicode: true
			time_as_unix:   true
		)
		op.reload = reload
		op.waits = [repo.store_request('reload_diff_bases_apply', &op, mut cx)]
		op.phase = 'reload_apply'
		repo.operations[id] = op.clone()
		return
	}
	if op.phase == 'reload_apply' {
		reply := cx.take_reply(op.waits[0]) or { return }
		repo_reply_result(reply) or {
			repo.finish_repository_operation(id, RepositoryResult{}, err.msg(), false, mut cx)
			return
		}
		repo.finish_repository_operation(id, RepositoryResult{}, none, false, mut cx)
	}
}
