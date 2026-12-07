// SPDX-License-Identifier: GPL-3.0-or-later
module calldiagnostics

import json2

fn optional_number(value ?f64) json2.Any {
	if number := value { return json2.Any(number) }
	return json2.Any(json2.Null{})
}

pub fn (stats &CallStats) to_json() json2.Any {
	mut output := map[string]json2.Any{}
	output['latency_ms'] = optional_number(stats.latency_ms)
	output['jitter_ms'] = optional_number(stats.jitter_ms)
	output['packet_loss_pct'] = optional_number(stats.packet_loss_pct)
	output['connection_quality'] = if value := stats.connection_quality {
		value.serialize()
	} else {
		json2.Any(json2.Null{})
	}
	output['effective_quality'] = if value := stats.effective_quality {
		value.serialize()
	} else {
		json2.Any(json2.Null{})
	}
	output['input_lag_ms'] = if value := stats.input_lag {
		value.serialize()
	} else {
		json2.Any(json2.Null{})
	}
	return json2.Any(output)
}

pub fn (audio &RemoteAudioDiagnostics) to_json() json2.Any {
	mut output := map[string]json2.Any{}
	output['participant_id'] = audio.participant_id.clone()
	output['track_id'] = audio.track_id.clone()
	output['packets_received'] = audio.packets_received
	output['packets_lost'] = audio.packets_lost
	output['jitter_ms'] = audio.jitter_ms
	output['concealed_samples'] = audio.concealed_samples
	output['concealment_events'] = audio.concealment_events
	output['inserted_samples_for_deceleration'] = audio.inserted_samples_for_deceleration
	output['removed_samples_for_acceleration'] = audio.removed_samples_for_acceleration
	output['frames_received'] = audio.frames_received
	output['frames_dropped'] = audio.frames_dropped
	output['queue_underflows'] = audio.queue_underflows
	output['current_queue_depth'] = audio.current_queue_depth
	output['maximum_queue_depth'] = audio.maximum_queue_depth
	output['packet_loss_pct'] = optional_number(audio.packet_loss_pct)
	output['jitter_buffer_delay_ms'] = optional_number(audio.jitter_buffer_delay_ms)
	return json2.Any(output)
}

pub fn (snapshot &CallDiagnosticsSnapshot) to_json() json2.Any {
	mut audio := []json2.Any{}
	for i in 0 .. snapshot.remote_audio.len {
		item := &snapshot.remote_audio[i]
		audio << item.to_json()
	}
	return json2.Any({
		'elapsed_ms':   snapshot.elapsed.serialize()
		'stats':        snapshot.stats.to_json()
		'remote_audio': json2.Any(audio)
	})
}

pub fn (report &CallDiagnosticsReport) to_json() json2.Any {
	mut samples := []json2.Any{}
	for i in 0 .. report.samples.len {
		sample := &report.samples[i]
		samples << sample.get().to_json()
	}
	return json2.Any({
		'schema_version': json2.Any(report.schema_version)
		'samples':        json2.Any(samples)
	})
}
