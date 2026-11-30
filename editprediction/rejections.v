// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

pub fn handle_rejected_predictions(mut worker RejectionWorker, mut host Host) {
	if worker.finished { return }
	if worker.in_flight.len > 0 {
		if !poll_http_task(mut worker.in_flight[0], &host.api) { return }
		done := worker.in_flight.pop()
		if done.status == .ready {
			worker.batch.delete_many(worker.flush_start, worker.batch.len - worker.flush_start)
		} else {
			log_error(mut host, done.error_message.clone())
		}
	}
	for {
		if worker.incoming.len > 0 {
			message := worker.incoming[0].clone()
			worker.incoming.delete(0)
			worker.batch << message.rejection.clone()
			worker.triggering_organization = message.organization_id.clone()
			worker.wake_at = host.now_ns + reject_request_debounce_ns
			if worker.batch.len < 50 && worker.incoming.len > 0 { continue }
			if worker.batch.len < 50 && !worker.closed { return }
		} else if deadline := worker.wake_at {
			if !worker.closed && host.now_ns < deadline { return }
		} else {
			if worker.closed { worker.finished = true }
			return
		}
		worker.wake_at = none
		if worker.batch.len == 0 {
			if worker.closed { worker.finished = true }
			return
		}
		worker.flush_start = if worker.batch.len > 100 { worker.batch.len - 100 } else { 0 }
		url := host.api.build_url('/predict_edits/reject') or { panic(err.msg()) }
		rejections := worker.batch[worker.flush_start..].clone()
		body := rejections_json(&rejections)
		task := send_api_request(HttpRequest{ url: url, body: body.bytes() }, &worker.client, &worker.token, &worker.triggering_organization, worker.app_version.clone(), .rejected, &host.api) or {
			log_error(mut host, err.msg())
			if worker.incoming.len > 0 { continue }
			if worker.closed { worker.finished = true }
			return
		}
		worker.in_flight = [task]
		return
	}
}

pub fn rateable_predictions(store &EditPredictionStore) []EditPrediction {
	return store.rateable_predictions.clone()
}

pub fn rateable_predictions_count(store &EditPredictionStore) int {
	return store.rateable_predictions.len
}

pub fn is_prediction_rated(store &EditPredictionStore, id string) bool {
	return id in store.rated_predictions
}

pub fn rate_prediction(mut store EditPredictionStore, prediction &EditPrediction, rating Rating, expected_output OptionalString, feedback string, mut host Host) {
	if prediction.id !in store.rated_predictions {
		store.rated_predictions << prediction.id.clone()
	}
	output := host.api.prediction_diff(prediction)
	store.feedback_tasks << FeedbackTask{ organization_id: host.user.organization_id.clone(), inputs_error: prediction.inputs_error.clone(), body: FeedbackBody{ request_id: prediction.id.clone(), rating: rating, inputs_json: prediction.inputs_json.clone(), output: output, expected_output: expected_output.clone(), feedback: feedback.clone() }, client: store.client.clone() }
	notify(mut host, store)
}

pub fn poll_feedback_tasks(mut store EditPredictionStore, mut host Host) {
	mut tasks := store.feedback_tasks.clone()
	store.feedback_tasks.clear()
	for mut feedback in tasks {
		if !feedback.started {
			feedback.started = true
			if !feedback.organization_id.present {
				log_error(mut host, 'no organization selected')
				continue
			}
			if feedback.inputs_error.present {
				log_error(mut host, feedback.inputs_error.value.clone())
				continue
			}
			body := FeedbackBody{ organization_id: feedback.organization_id.value.clone(), request_id: feedback.body.request_id.clone(), rating: feedback.body.rating, inputs_json: feedback.body.inputs_json.clone(), output: feedback.body.output.clone(), expected_output: feedback.body.expected_output.clone(), feedback: feedback.body.feedback.clone() }
			ticket := host.api.start_task(TaskRequest{ kind: .feedback, feedback: [body], client: feedback.client.clone() }) or {
				log_error(mut host, err.msg())
				continue
			}
			feedback.task = [share_task(ticket)]
		}
		if feedback.task.len == 0 { continue }
		task := feedback.task[0].clone()
		reply := task_snapshot(&task, &host.api)
		if reply.status == .pending {
			store.feedback_tasks << feedback.clone()
		} else if reply.status == .failed {
			log_error(mut host, reply.error_message.clone())
		}
	}
}
