// SPDX-License-Identifier: GPL-3.0-or-later
module predictionanthropic

import modules.llm.providers.anthropicclient as wire
import json2

fn log(mut host Host, level string, message string) { host.log(&level, &message) }

fn decoded_updates(results &[]BatchResult, batch_id &string, importing bool, mut host Host) !CacheUpdates {
	mut updates := []CacheUpdate{}
	mut successes := 0
	mut errors := 0
	for result in *results {
		hash := result.custom_id.trim_string_left('req_hash_')
		match result.kind {
			.succeeded {
				text := host.serialize_response(&result.message)!
				updates << CacheUpdate{ request_hash: hash.clone(), response_json: text, batch_id: batch_id.clone() }
				successes++
			}
			.errored {
				log(mut host, 'error', 'Batch request ${hash} failed: ${result.error_type}: ${result.error_message}')
				text := error_json(&result.error_type, &result.error_message)
				updates << CacheUpdate{ request_hash: hash.clone(), response_json: text, batch_id: batch_id.clone() }
				errors++
			}
			.canceled, .expired {
				if result.kind == .canceled {
					log(mut host, 'warn', 'Batch request ${hash} was canceled')
				} else {
					log(mut host, 'warn', 'Batch request ${hash} expired')
				}
				errors++
				if !importing {
					kind := if result.kind == .canceled { 'canceled' } else { 'expired' }
					message := if result.kind == .canceled {
						'Batch request was canceled'
					} else {
						'Batch request expired'
					}
					updates << CacheUpdate{ request_hash: hash.clone(), response_json: error_json(&kind, &message), batch_id: batch_id.clone() }
				}
			}
		}
	}
	return CacheUpdates{ values: updates, success_count: successes, error_count: errors }
}

fn error_json(kind &string, message &string) string {
	return '{"error":{"type":${json2.encode(*kind)},"message":${json2.encode(*message)}}}'
}

fn (client &BatchingLlmClient) write_updates(updates &[]CacheUpdate, importing bool, mut host Host) ! {
	mut mutex := unsafe { client.mutex.value }
	mutex.lock()
	defer { mutex.unlock() }
	name := if importing { 'batch_import' } else { 'batch_download' }
	host.begin_savepoint(client.connection.get(), &name)!
	mut committed := false
	defer { if !committed { host.rollback_savepoint(client.connection.get(), &name) or {} } }
	for update in *updates {
		if importing {
			// Use INSERT OR REPLACE to handle both new entries and updating existing ones
			parameters := [?string(update.request_hash.clone()), ?string(update.request_hash.clone()),
				?string(update.response_json.clone()), ?string(update.batch_id.clone())]
			host.execute(client.connection.get(), &import_sql, &parameters)!
		} else {
			parameters := [?string(update.response_json.clone()), ?string(update.request_hash.clone())]
			host.execute(client.connection.get(), &download_sql, &parameters)!
		}
	}
	host.release_savepoint(client.connection.get(), &name)!
	committed = true
}

/// Import batch results from external batch IDs (useful for recovering after database loss)
pub fn (client &BatchingLlmClient) import_batches(ids &[]string, mut host Host) ! {
	for batch_id in *ids {
		log(mut host, 'info', 'Importing batch ${batch_id}')
		status := host.retrieve_batch(client.http_client.get(), &api_url, &client.api_key, &batch_id) or { return error('Failed to retrieve batch ${batch_id}: ${err.msg()}') }
		log(mut host, 'info', 'Batch ${batch_id} status: ${status.processing_status}')
		if status.processing_status != 'ended' {
			log(mut host, 'warn', 'Batch ${batch_id} is not finished (status: ${status.processing_status}), skipping')
			continue
		}
		results := host.retrieve_batch_results(client.http_client.get(), &api_url, &client.api_key, &batch_id) or { return error('Failed to retrieve batch results for ${batch_id}: ${err.msg()}') }
		updates := decoded_updates(&results, &batch_id, true, mut host)!
		client.write_updates(&updates.values, true, mut host)!
		log(mut host, 'info', 'Imported batch ${batch_id}: ${updates.success_count} successful, ${updates.error_count} errors')
	}
}

fn (client &BatchingLlmClient) pending_ids(mut host Host) ![]string {
	mut mutex := unsafe { client.mutex.value }
	mutex.lock()
	defer { mutex.unlock() }
	parameters := []?string{}
	rows := host.select(client.connection.get(), &pending_ids_sql, &parameters)!
	mut ids := []string{}
	for row in rows {
		if row.values.len > 0 {
			if value := row.values[0] { ids << value.clone() }
		}
	}
	return ids
}

pub fn (client &BatchingLlmClient) download_finished_batches(mut host Host) ! {
	ids := client.pending_ids(mut host)!
	for batch_id in ids {
		status := host.retrieve_batch(client.http_client.get(), &api_url, &client.api_key, &batch_id)!
		log(mut host, 'info', 'Batch ${batch_id} status: ${status.processing_status}')
		if status.processing_status != 'ended' { continue }
		results := host.retrieve_batch_results(client.http_client.get(), &api_url, &client.api_key, &batch_id)!
		updates := decoded_updates(&results, &batch_id, false, mut host)!
		client.write_updates(&updates.values, false, mut host)!
		log(mut host, 'info', 'Downloaded ${updates.success_count} successful requests')
	}
}

fn (client &BatchingLlmClient) pending_rows(mut host Host) ![]SqlRow {
	mut mutex := unsafe { client.mutex.value }
	mutex.lock()
	defer { mutex.unlock() }
	parameters := [?string(batch_chunk_size.str())]
	return host.select(client.connection.get(), &pending_requests_sql, &parameters)!
}

fn restore_messages(saved &SerializableRequest) []wire.Message {
	mut result := []wire.Message{}
	for message in saved.messages {
		role := match message.role {
			'assistant' { wire.Role.assistant }
			'system' { wire.Role.system }
			else { wire.Role.user }
		}
		result << wire.Message{ role: role, content: [wire.RequestContent{ kind: .text, text: message.content.clone() }] }
	}
	return result
}

fn take_batch(mut current PendingBatch) PendingBatch {
	mut rows := []PendingRequest{cap: current.rows.len}
	for current.rows.len > 0 { rows << current.rows.pop() }
	rows.reverse_in_place()
	size := current.size
	current.size = 0
	return PendingBatch{ rows: rows, size: size }
}

fn append_pending_rows(rows &[]SqlRow, mut current PendingBatch, mut pending map[string]bool, mut full []PendingBatch, size_limit u64, mut host Host) !int {
	mut new_rows := 0
	for row in *rows {
		if row.values.len < 2 { return error('cache request row has fewer than two columns') }
		hash := row.values[0] or { return error('cache request hash is null') }
		// Skip rows already added to current_batch_rows but not yet uploaded
		if hash in pending { continue }
		source := row.values[1] or { return error('cache request is null') }
		saved := json2.decode[SerializableRequest](source)!
		params := completion_request(&saved.model, saved.max_tokens, restore_messages(&saved))
		request := BatchRequest{ custom_id: 'req_hash_${hash}', params: params }
		// Estimate the serialized size of this request
		serialized := host.serialize_batch_request(&request)!
		size := u64(serialized.len)
		// If adding this request would exceed the limit, start a new batch
		if current.rows.len > 0 && current.size + size > size_limit {
			full << take_batch(mut current)
		}
		pending[hash] = true
		current.rows << PendingRequest{ hash: hash.clone(), request: request }
		current.size += size
		new_rows++
	}
	return new_rows
}

fn (client &BatchingLlmClient) assign_batch(hashes &[]string, id &string, mut host Host) ! {
	mut mutex := unsafe { client.mutex.value }
	mutex.lock()
	defer { mutex.unlock() }
	name := 'batch_upload'
	host.begin_savepoint(client.connection.get(), &name)!
	mut committed := false
	defer { if !committed { host.rollback_savepoint(client.connection.get(), &name) or {} } }
	for hash in *hashes {
		parameters := [?string(id.clone()), ?string(hash.clone())]
		host.execute(client.connection.get(), &upload_sql, &parameters)!
	}
	host.release_savepoint(client.connection.get(), &name)!
	committed = true
}

fn upload_batch(client &BatchingLlmClient, batch PendingBatch, final_batch bool, mut pending map[string]bool, total int, mut host Host) !UploadedBatch {
	mut hashes := []string{}
	for row in batch.rows { hashes << row.hash.clone() }
	if !final_batch {
		// Remove uploaded hashes from pending set
		for hash in hashes { pending.delete(hash) }
	}
	mut requests := []BatchRequest{}
	// A borrowed scan clones each immutable request into the owned API input.
	for row in batch.rows { requests << row.request.clone() }
	length := requests.len
	megabytes := f64(batch.size) / (1024.0 * 1024.0)
	if final_batch {
		log(mut host, 'info', 'Uploading final batch with ${length} requests (~${megabytes:.2f} MB)')
	} else {
		log(mut host, 'info', 'Uploading batch with ${length} requests (~${megabytes:.2f} MB)')
	}
	created := host.create_batch(client.http_client.get(), &api_url, &client.api_key, &requests)!
	client.assign_batch(&hashes, &created.id, mut host)!
	log(mut host, 'info', 'Uploaded batch ${created.id} with ${length} requests (${total + length} total)')
	return UploadedBatch{ id: created.id.clone(), total: total + length }
}

pub fn (client &BatchingLlmClient) upload_pending_requests(mut host Host) ![]string {
	return upload_with_size_limit(client, max_batch_size_bytes, mut host)!
}

fn upload_with_size_limit(client &BatchingLlmClient, size_limit u64, mut host Host) ![]string {
	mut ids := []string{}
	mut total := 0
	mut current := PendingBatch{}
	mut pending := map[string]bool{}
	for {
		rows := client.pending_rows(mut host)!
		if rows.len == 0 { break }
		// Split rows into sub-batches based on size
		mut full := []PendingBatch{}
		new_rows := append_pending_rows(&rows, mut current, mut pending, mut full, size_limit, mut host)!
		// If no new rows were added this iteration, all pending requests are already
		// in current_batch_rows, so we should break to avoid an infinite loop
		if new_rows == 0 { break }
		// Only upload full batches, keep the partial batch for the next iteration
		// Upload each sub-batch
		for full.len > 0 {
			uploaded := upload_batch(client, full.pop_left(), false, mut pending, total, mut host)!
			ids << uploaded.id.clone()
			total = uploaded.total
		}
	}
	// Upload any remaining partial batch at the end
	if current.rows.len > 0 {
		uploaded := upload_batch(client, take_batch(mut current), true, mut pending, total, mut host)!
		ids << uploaded.id.clone()
		total = uploaded.total
	}
	if ids.len > 0 {
		log(mut host, 'info', 'Finished uploading ${ids.len} batches with ${total} total requests')
	}
	return ids
}
