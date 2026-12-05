// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprediction

import sync.arc

// Rust Duration::as_millis returns u128; preserve both halves at the serde boundary.
pub struct Milliseconds {
pub:
	high u64
	low  u64
}

pub struct CurrentPrediction {
pub:
	prediction         PredictionResult
	e2e_latency_millis Milliseconds
}

pub struct AcceptBody {
pub:
	request_id     string
	model_version  ?string
	e2e_latency_ms ?Milliseconds
}

pub struct AcceptJob {
	body AcceptBody
	auth Auth
}

pub struct AcceptRequest {
pub:
	url  string
	body string
}

// A retry calls this again, matching Rust's request-building closure/body.clone().
pub fn (request &AcceptRequest) build_request() AcceptRequest {
	return AcceptRequest{ url: request.url.clone(), body: request.body.clone() }
}

pub interface AcceptHost {
mut:
	serialize_accept_body(body &AcceptBody) !string
	build_zed_llm_url(client &arc.Arc[NativeHandle], path &string) !string
	send_accept_api_request(request &AcceptRequest, auth Auth) !
	log_accept_error(message &string)
}

pub fn edit_prediction_accepted(store &PredictionStore, current_prediction CurrentPrediction, mut setup SetupHost, mut executor PredictionExecutor) {
	if store.raw_config != none {
		drop_owned(current_prediction)
		return
	}
	body := AcceptBody{
		request_id:     current_prediction.prediction.prediction.id.clone()
		model_version:  clone_optional(current_prediction.prediction.prediction.model_version)
		e2e_latency_ms: Milliseconds{ high: current_prediction.e2e_latency_millis.high, low: current_prediction.e2e_latency_millis.low }
	}
	auth := Auth{ client: store.client.clone(), llm_token: store.llm_token.clone(), organization_id: setup.organization_id(), app_version: setup.app_version() }
	drop_owned(current_prediction)
	executor.spawn_accept(AcceptJob{ body: body, auth: auth })
}

fn perform_accept(job &AcceptJob, mut host AcceptHost) ! {
	body := host.serialize_accept_body(&job.body)!
	path := '/predict_edits/accept'
	url := host.build_zed_llm_url(&job.auth.client, &path)!
	request := AcceptRequest{ url: url, body: body }
	host.send_accept_api_request(&request, job.auth.clone())!
}

pub fn (job AcceptJob) run(mut host AcceptHost) {
	perform_accept(&job, mut host) or {
		message := err.msg()
		host.log_accept_error(&message)
	}
	drop_owned(job)
}
