// SPDX-License-Identifier: GPL-3.0-or-later
module diffbufferlist
import sync.arc
pub enum LoadStage { idle opening diff conflict done failed }
pub struct LoadTask {
mut:
    base DiffBase
    branch ?TreeDiffStatus
    project_path string
    repo arc.Arc[Repository]
    store arc.Arc[GitStore]
    stage LoadStage
    request []NativeTask
    main_buffer ?arc.Arc[Buffer]
    display_buffer ?arc.Arc[Buffer]
    changes ?arc.Arc[BufferDiff]
}
/// Not started until polled, so the consumer controls load concurrency.
pub fn load_buffer(base DiffBase, branch ?TreeDiffStatus, project_path string, repo arc.Arc[Repository], store arc.Arc[GitStore]) LoadTask {
    return LoadTask{base: base, branch: branch, project_path: project_path, repo: repo, store: store}
}
fn (mut task LoadTask) failed(message string) !LoadPoll {
    task.request.clear()
    task.stage = .failed
    return error(message)
}
pub fn (mut task LoadTask) poll(host &Host) !LoadPoll {
    if task.stage in [.done, .failed] { return error('load future already completed') }
    if task.stage == .idle {
        task.request << host.begin_open(task.store.get(), &task.project_path)
        task.stage = .opening
        return LoadPoll{}
    }
    if task.request.len == 0 { return error('missing load request') }
    mut request := task.request.pop()
    reply := host.poll_load(&request) or { drop_owned(request); return task.failed(err.msg()) }
    if !reply.ready { task.request << request; return LoadPoll{} }
    request.finish()
    drop_owned(request)
    task.request.clear()
    match task.stage {
        .opening {
            buffer := reply.buffer_copy() or { return task.failed('missing opened buffer') }
            task.main_buffer = buffer.clone()
            mut mode := DiffMode.uncommitted
            mut old := ?Oid(none)
            match task.base.kind {
                .head {}
                .index { mode = .unstaged }
                .staged { mode = .staged }
                .merge {
                    if branch := task.branch {
                        mode = .since_oid
                        if branch.kind != .added { old = branch.old }
                    }
                }
            }
            task.request << host.begin_diff(task.store.get(), task.repo.get(), buffer.get(), mode, old)
            task.stage = .diff
            return LoadPoll{}
        }
        .diff {
            diff := reply.diff_copy() or { return task.failed('missing buffer diff') }
            task.changes = diff.clone()
            if task.base.kind == .staged {
                index := reply.index_copy() or { return task.failed('missing staged index buffer') }
                task.display_buffer = index.clone()
                return task.finish(none)
            }
            main := task.main_copy() or { return task.failed('missing main buffer') }
            task.display_buffer = main.clone()
            task.request << host.begin_conflict(task.store.get(), main.get())
            task.stage = .conflict
            return LoadPoll{}
        }
        .conflict {
            conflict := reply.conflict_copy() or { return task.failed('missing conflict set') }
            return task.finish(conflict.clone())
        }
        else { return task.failed('invalid load stage') }
    }
}
fn (mut task LoadTask) finish(conflict ?arc.Arc[ConflictSet]) !LoadPoll {
    main := task.main_copy() or { return task.failed('missing main buffer') }
    display := task.display_copy() or { return task.failed('missing display buffer') }
    changes := task.diff_copy() or { return task.failed('missing diff') }
    loaded := LoadedDiffBuffer{display_buffer: display.clone(), main_buffer: main.clone(), diff: changes.clone(), conflict_set: conflict}
    task.main_buffer = none
    task.display_buffer = none
    task.changes = none
    task.stage = .done
    return LoadPoll{ready: true, loaded: loaded}
}

fn (reply &LoadReply) buffer_copy() ?arc.Arc[Buffer] { if value := reply.buffer { return value.clone() }; return none }
fn (reply &LoadReply) diff_copy() ?arc.Arc[BufferDiff] { if value := reply.diff { return value.clone() }; return none }
fn (reply &LoadReply) index_copy() ?arc.Arc[Buffer] { if value := reply.index_buffer { return value.clone() }; return none }
fn (reply &LoadReply) conflict_copy() ?arc.Arc[ConflictSet] { if value := reply.conflict { return value.clone() }; return none }
fn (task &LoadTask) main_copy() ?arc.Arc[Buffer] { if value := task.main_buffer { return value.clone() }; return none }
fn (task &LoadTask) display_copy() ?arc.Arc[Buffer] { if value := task.display_buffer { return value.clone() }; return none }
fn (task &LoadTask) diff_copy() ?arc.Arc[BufferDiff] { if value := task.changes { return value.clone() }; return none }
