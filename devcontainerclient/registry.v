// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

pub fn ghcr_registry() string { return 'ghcr.io' }

pub fn devcontainer_templates_repository() string { return 'devcontainers/templates' }

pub fn devcontainer_features_repository() string { return 'devcontainers/features' }

pub enum RegistryKind {
	templates
	features
}

enum RegistryStage {
	token
	manifest
	blob
	complete
}

pub struct RegistryResult implements Owned, Drop {
pub mut:
	templates []DevContainerTemplate
	features  []DevContainerFeature
	errors    []string
mut:
	released bool
}

@[markused]
pub fn (mut result RegistryResult) drop() {
	if result.released { return }
	result.released = true
	for result.templates.len > 0 {
		value := result.templates.pop()
		drop_owned(value)
	}
	for result.features.len > 0 {
		value := result.features.pop()
		drop_owned(value)
	}
	release_strings(mut result.errors)
	unsafe {
		result.templates.free()
		result.features.free()
	}
}

pub struct RegistryTask implements Owned, Drop {
	host   Host
	client Object
	kind   RegistryKind
mut:
	stage      RegistryStage
	token      string
	digest     string
	operations []NativeOperation
	results    []RegistryResult
	released   bool
}

pub fn get_ghcr_templates(client Object, host &Host) RegistryTask {
	return RegistryTask{ client: client, host: host.clone(), kind: .templates }
}

pub fn get_ghcr_features(client Object, host &Host) RegistryTask {
	return RegistryTask{ client: client, host: host.clone(), kind: .features }
}

pub fn (mut task RegistryTask) poll() !bool {
	for {
		if task.stage == .complete { return true }
		if task.operations.len == 0 {
			request := match task.stage {
				.token {
					// The feature source also authenticates against templates.
					NativeRequest{ op: .oci_token, registry: ghcr_registry().clone(), repository: devcontainer_templates_repository().clone(), objects: [task.client.clone()] }
				}
				.manifest {
					NativeRequest{ op: .oci_manifest, token: task.token.clone(), registry: ghcr_registry().clone(), repository: task.repository(), objects: [task.client.clone()] }
				}
				.blob {
					NativeRequest{ op: if task.kind == .templates {
						NativeOp.oci_templates_blob
					} else {
						NativeOp.oci_features_blob
					}, token: task.token.clone(), registry: ghcr_registry().clone(), repository: task.repository(), digest: task.digest.clone(), objects: [task.client.clone()] }
				}
				.complete { return true }
			}
			task.operations << start_operation(&task.host, request)!
		}
		if !task.operations[0].poll()! { return false }
		mut reply := task.operations[0].take()!
		mut operation := task.operations.pop()
		operation.drop()
		if reply.errors.len > 0 {
			task.results << RegistryResult{ errors: [reply.errors.pop()] }
			drop_owned(reply)
			task.stage = .complete
			return true
		}
		match task.stage {
			.token {
				if reply.strings.len != 1 {
					drop_owned(reply)
					return error('OCI token adapter requires one token')
				}
				task.token = reply.strings.pop()
				task.stage = .manifest
			}
			.manifest {
				// Preserve Rust manifest.layers[0]: an empty manifest is invalid.
				task.digest = reply.layers[0].clone()
				task.stage = .blob
			}
			.blob {
				repository := '${ghcr_registry()}/${task.repository()}'
				mut result := RegistryResult{}
				if task.kind == .templates {
					for reply.templates.len > 0 {
						mut template := take_template(mut reply.templates)
						release_strings(mut template.source_repository)
						template.source_repository = [repository.clone()]
						result.templates << template
					}
					result.templates.reverse_in_place()
				} else {
					for reply.features.len > 0 {
						mut feature := take_feature(mut reply.features)
						release_strings(mut feature.source_repository)
						feature.source_repository = [repository.clone()]
						result.features << feature
					}
					result.features.reverse_in_place()
				}
				drop_owned(repository)
				task.results << result
				task.stage = .complete
			}
			.complete {}
		}
		drop_owned(reply)
	}
	return false
}

fn (task &RegistryTask) repository() string {
	return if task.kind == .templates {
		devcontainer_templates_repository().clone()
	} else {
		devcontainer_features_repository().clone()
	}
}

pub fn (mut task RegistryTask) take() !RegistryResult {
	if task.results.len != 1 { return error('Registry task has no unconsumed result') }
	return task.results.pop()
}

@[markused]
pub fn (mut task RegistryTask) drop() {
	if task.released { return }
	task.released = true
	for task.operations.len > 0 {
		mut value := task.operations.pop()
		value.drop()
	}
	for task.results.len > 0 {
		mut value := task.results.pop()
		value.drop()
	}
	unsafe {
		task.operations.free()
		task.results.free()
		task.token.free()
		task.digest.free()
	}
	task.client.drop()
	task.host.drop()
}
