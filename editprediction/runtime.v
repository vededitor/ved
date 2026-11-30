// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

pub fn poll_store(mut store EditPredictionStore, mut host Host) ! {
	poll_available_experiments(mut store, mut host)
	for project in store.projects {
		for entry in project.file_contexts {
			contexts := upgrade_file_context(&entry.context, entry.id)
			if contexts.values.len > 0 {
				_ = poll_git_changed_file_sets(&contexts.values[0], mut host)
			}
		}
	}
	poll_prediction_refreshes(mut store, mut host)!
	handle_rejected_predictions(mut store.rejection_worker, mut host)
	run_settled_predictions_worker(mut store, mut host)
	poll_settled_batches(mut store.settlement_worker, mut host)
	poll_feedback_tasks(mut store, mut host)
}

// GPUI owns the executor outside the entity. Its release adapter transfers
// detached work before destroying the store, then drives this owning record.
pub struct DetachedWork implements Owned {
pub mut:
	rejections  RejectionWorker
	settlements SettlementWorker
	feedback    []FeedbackTask
	predictions []DetachedPrediction
}

pub fn detach_store_background(mut store EditPredictionStore) DetachedWork {
	mut rejections := store.rejection_worker.clone()
	rejections.closed = true
	mut settlements := store.settlement_worker.clone()
	settlements.closed = true
	settlements.finished = true
	feedback := store.feedback_tasks.clone()
	predictions := store.detached_predictions.clone()
	store.rejection_worker = RejectionWorker{ closed: true, finished: true }
	store.settlement_worker = SettlementWorker{ closed: true, finished: true }
	store.feedback_tasks.clear()
	store.detached_predictions.clear()
	return DetachedWork{ rejections: rejections.clone(), settlements: settlements.clone(), feedback: feedback.clone(), predictions: predictions.clone() }
}

pub fn poll_detached_work(mut work DetachedWork, mut host Host) bool {
	poll_predictions_after_store_release(mut work, &host)
	handle_rejected_predictions(mut work.rejections, mut host)
	poll_settled_batches(mut work.settlements, mut host)
	mut temporary := EditPredictionStore{ feedback_tasks: work.feedback.clone() }
	work.feedback.clear()
	poll_feedback_tasks(mut temporary, mut host)
	work.feedback = temporary.feedback_tasks.clone()
	return work.rejections.finished && work.settlements.batches.len == 0 && work.feedback.len == 0 && work.predictions.len == 0
}

fn poll_predictions_after_store_release(mut work DetachedWork, host &Host) {
	mut pending := work.predictions.clone()
	work.predictions.clear()
	for mut item in pending {
		if item.pending.phase == .finished { continue }
		if item.pending.phase in [.debounce, .throttle] {
			if host.now_ns < item.pending.wake_at { work.predictions << item.clone() }
			continue
		}
		if item.pending.request.len == 0 { continue }
		if !poll_request_prediction(mut item.pending.request[0], &host.api) {
			work.predictions << item.clone()
		}
	}
}

pub fn example_summary() string {
	mut recent := []RecentFile{}
	push_recent_file(mut recent, RecentFile{ path: 'main.v', cursor_position: u64(8) })
	push_recent_file(mut recent, RecentFile{ path: 'other.v' })
	push_recent_file(mut recent, RecentFile{ path: 'main.v' })
	mut store := EditPredictionStore{}
	mut host := Host{ now_ns: 1 }
	store.request_backoff_until = host.now_ns + request_timeout_backoff_ns
	backing_off := request_backoff_active(mut store, host.now_ns)
	config := parse_zeta_format('v0318') or { 'invalid' }
	return 'editprediction: ${recent.len} recent files; cursor=${recent[0].cursor_position or { 0 }}; backoff=${backing_off}; format=${config}'
}
