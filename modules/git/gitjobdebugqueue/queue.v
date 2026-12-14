// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/project/src/git_store/job_debug_queue.rs.
module gitjobdebugqueue

import time
import json
import json2
import modules.gpui.gpuisharedstring

pub type JobId = u64

pub const max_completed_jobs = 500

pub struct PendingJob {
pub:
    id JobId
    description gpuisharedstring.SharedString
    key ?gpuisharedstring.SharedString
    enqueued_at u64
}

pub struct RunningJob {
pub:
    id JobId
    description gpuisharedstring.SharedString
    key ?gpuisharedstring.SharedString
    enqueued_at u64
    started_at u64
}

pub struct CompletedJob {
pub:
    id JobId
    description gpuisharedstring.SharedString
    key ?gpuisharedstring.SharedString
    enqueued_at u64
    started_at ?u64
    completed_at u64
    status CompletedJobStatus
}

pub enum CompletedJobStatus {
    finished
    skipped
}

pub struct GitJobDebugQueue {
mut:
    pending []PendingJob
    running []RunningJob
    completed []CompletedJob
}

pub fn new_queue() GitJobDebugQueue { return GitJobDebugQueue{} }

pub fn (mut queue GitJobDebugQueue) add(id JobId, description &string, key ?gpuisharedstring.SharedString) {
    queue.add_at(id, description, key, time.sys_mono_now())
}

pub fn (mut queue GitJobDebugQueue) add_at(id JobId, description &string, key ?gpuisharedstring.SharedString, now u64) {
    queue.pending << PendingJob{id: id, description: gpuisharedstring.new(description), key: key, enqueued_at: now}
}

fn clone_key(key &?gpuisharedstring.SharedString) ?gpuisharedstring.SharedString {
    if value := *key { return value.clone() }
    return none
}

pub fn (mut queue GitJobDebugQueue) mark_running(id JobId) {
    queue.mark_running_at(id, time.sys_mono_now())
}

pub fn (mut queue GitJobDebugQueue) mark_running_at(id JobId, now u64) {
    for i in 0 .. queue.pending.len {
        if queue.pending[i].id != id { continue }
        // Safe to remove: index was just found by position(), so it's in bounds.
        // Retain the shared string handles before releasing the pending entry.
        job := RunningJob{
            id: id
            description: queue.pending[i].description.clone()
            key: clone_key(&queue.pending[i].key)
            enqueued_at: queue.pending[i].enqueued_at
            started_at: now
        }
        queue.pending.delete(i)
        queue.running << job
        return
    }
}

pub fn (mut queue GitJobDebugQueue) mark_unfinished_complete(status CompletedJobStatus) {
    mut ids := []JobId{}
    for job in queue.pending { ids << job.id }
    for job in queue.running { ids << job.id }
    for id in ids { queue.mark_complete(id, status) }
}

pub fn (mut queue GitJobDebugQueue) mark_complete(id JobId, status CompletedJobStatus) {
    queue.mark_complete_at(id, status, time.sys_mono_now())
}

fn (mut queue GitJobDebugQueue) push_completed(job CompletedJob) {
    queue.completed << job
    while queue.completed.len > max_completed_jobs { queue.completed.delete(0) }
}

pub fn (mut queue GitJobDebugQueue) mark_complete_at(id JobId, status CompletedJobStatus, now u64) {
    for i in 0 .. queue.running.len {
        if queue.running[i].id != id { continue }
        job := CompletedJob{
            id: id
            description: queue.running[i].description.clone()
            key: clone_key(&queue.running[i].key)
            enqueued_at: queue.running[i].enqueued_at
            started_at: queue.running[i].started_at
            completed_at: now
            status: status
        }
        queue.running.delete(i)
        queue.push_completed(job)
        return
    }
    for i in 0 .. queue.pending.len {
        if queue.pending[i].id != id { continue }
        job := CompletedJob{
            id: id
            description: queue.pending[i].description.clone()
            key: clone_key(&queue.pending[i].key)
            enqueued_at: queue.pending[i].enqueued_at
            completed_at: now
            status: status
        }
        queue.pending.delete(i)
        queue.push_completed(job)
        return
    }
}

fn format_duration(ns u64) string {
    secs := f64(ns) / 1e9
    if secs < 0.001 { return '${secs * 1e6:.0}us' }
    if secs < 1 { return '${secs * 1000:.0}ms' }
    if secs < 60 { return '${secs:.0}s' }
    if secs < 3600 { return '${secs / 60:.0}m' }
    return '${secs / 3600:.0}h'
}

fn key_json(key &?gpuisharedstring.SharedString) string {
    if value := *key { return json.encode(value.str()) }
    return 'null'
}

fn base_entry(id JobId, description &gpuisharedstring.SharedString, key &?gpuisharedstring.SharedString, status &string, enqueued u64, now u64) string {
    return '{"id":${u64(id)},"description":${json.encode(description.str())},"key":${key_json(key)},"status":${json.encode(*status)},"enqueued":${json.encode(format_duration(now - enqueued) + ' ago')}'
}

fn format_pending(job &PendingJob, now u64) string {
    return base_entry(job.id, &job.description, &job.key, &'Pending', job.enqueued_at, now) + '}'
}

fn format_running(job &RunningJob, now u64) string {
    base := base_entry(job.id, &job.description, &job.key, &'Running', job.enqueued_at, now)
    wait := json.encode(format_duration(job.started_at - job.enqueued_at))
    run := json.encode(format_duration(now - job.started_at) + ' (still running)')
    return '${base},"wait_time":${wait},"run_time":${run}}'
}

fn format_completed(job &CompletedJob, now u64) string {
    status := if job.status == .finished { 'Finished' } else { 'Skipped' }
    base := base_entry(job.id, &job.description, &job.key, &status, job.enqueued_at, now)
    if started := job.started_at {
        wait := json.encode(format_duration(started - job.enqueued_at))
        run := json.encode(format_duration(job.completed_at - started))
        return '${base},"wait_time":${wait},"run_time":${run}}'
    }
    wait := json.encode(format_duration(job.completed_at - job.enqueued_at) + ' (skipped)')
    return '${base},"wait_time":${wait},"run_time":null}'
}

struct Entry {
    enqueued_at u64
    sequence int
    value string
}

fn compare_entry(a &Entry, b &Entry) int {
    if a.enqueued_at < b.enqueued_at { return -1 }
    if a.enqueued_at > b.enqueued_at { return 1 }
    return a.sequence - b.sequence
}

pub fn (queue &GitJobDebugQueue) to_debug_value_at(now u64) !json2.Any {
    mut entries := []Entry{}
    mut finished := 0
    mut skipped := 0
    for i in 0 .. queue.pending.len {
        job := &queue.pending[i]
        entries << Entry{job.enqueued_at, entries.len, format_pending(job, now)}
    }
    for i in 0 .. queue.running.len {
        job := &queue.running[i]
        entries << Entry{job.enqueued_at, entries.len, format_running(job, now)}
    }
    for i in 0 .. queue.completed.len {
        job := &queue.completed[i]
        if job.status == .finished { finished++ } else { skipped++ }
        entries << Entry{job.enqueued_at, entries.len, format_completed(job, now)}
    }
    entries.sort_with_compare(compare_entry)
    mut values := []string{}
    for i in 0 .. entries.len { values << entries[i].value.clone() }
    text := '{"summary":{"pending":${queue.pending.len},"running":${queue.running.len},"finished":${finished},"skipped":${skipped}},"entries":[${values.join(',')}]}'
    return json2.raw_decode(text)
}

pub fn (queue &GitJobDebugQueue) to_debug_value() !json2.Any {
    return queue.to_debug_value_at(time.sys_mono_now())
}

pub fn (queue &GitJobDebugQueue) to_debug_string() string {
    value := queue.to_debug_value() or { return '' }
    return json2.encode(value)
}
