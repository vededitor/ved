// Port of tooling/xtask/src/tasks/workflow_checks.rs (Zed rank 1242).
module workflowchecks

import os

pub enum YamlKind {
	null_value
	boolean
	number
	string
	sequence
	mapping
	tagged
}

// An owned YAML tree, with child indices instead of references into moving storage.
pub struct YamlNode {
pub:
	kind YamlKind
	text string
	keys []int
	children []int
}

pub struct YamlDocument {
pub:
	nodes []YamlNode
	root int
}

// A single kind of validation failure found within a workflow file.
pub enum ValidationKind {
	run_injection
	permissions
}

pub struct ValidationError {
pub:
	kind ValidationKind
	message string
}

// Placeholder boundary for the sibling YAML parser, validators, and annotation renderer.
pub interface WorkflowHost {
	parse_yaml(source &string) !YamlDocument
	workflow_folders() []string
	validate_permissions(document &YamlDocument) []string
	validate_run_command(command &string) []string
	render_annotation(path &string, source &string, issue &ValidationError) string
}

pub struct WorkflowFile {
pub:
	path string
	source string
	document YamlDocument
}

pub fn load(path &string, host &WorkflowHost) !WorkflowFile {
	source := os.read_file(*path) or {
		return error('failed to read workflow file ${*path}: ${err}')
	}
	document := host.parse_yaml(&source) or {
		return error('failed to parse workflow file ${*path}: ${err}')
	}
	return WorkflowFile{path: path.clone(), source: source, document: document}
}

pub fn workflow_files(host &WorkflowHost) []string {
	mut files := []string{}
	for folder in host.workflow_folders() {
		entries := os.ls(folder) or { continue }
		for name in entries {
			extension := os.file_ext(name)
			if extension == '.yaml' || extension == '.yml' {
				files << os.join_path(folder, name)
			}
		}
	}
	return files
}

pub fn validate_run_command(command &string, host &WorkflowHost) []string {
	return host.validate_run_command(command)
}

fn collect_run_injection_errors(document &YamlDocument, key &string, index int, host &WorkflowHost, mut errors []ValidationError) {
	if index < 0 || index >= document.nodes.len {
		return
	}
	node := &document.nodes[index]
	match node.kind {
		.mapping {
			for i, child in node.children {
				if i >= node.keys.len { continue }
				key_id := node.keys[i]
				if key_id < 0 || key_id >= document.nodes.len { continue }
				k := &document.nodes[key_id]
				empty := ''
				if k.kind == .string {
					collect_run_injection_errors(document, &k.text, child, host, mut errors)
				} else {
					collect_run_injection_errors(document, &empty, child, host, mut errors)
				}
			}
		}
		.sequence {
			for child in node.children {
				collect_run_injection_errors(document, key, child, host, mut errors)
			}
		}
		.string {
			if *key == 'run' {
				for message in validate_run_command(&node.text, host) {
					errors << ValidationError{kind: .run_injection, message: message}
				}
			}
		}
		else {}
	}
}

pub fn check_workflow(file &WorkflowFile, host &WorkflowHost) []ValidationError {
	mut issues := []ValidationError{}
	for message in host.validate_permissions(&file.document) {
		issues << ValidationError{kind: .permissions, message: message}
	}
	empty := ''
	collect_run_injection_errors(&file.document, &empty, file.document.root, host, mut issues)
	return issues
}

pub fn validate(host &WorkflowHost) ! {
	mut parse_errors := []string{}
	mut annotations := []string{}
	for path in workflow_files(host) {
		file := load(&path, host) or {
			parse_errors << err.msg()
			continue
		}
		for issue in check_workflow(&file, host) {
			annotations << host.render_annotation(&file.path, &file.source, &issue)
		}
	}
	if parse_errors.len > 0 {
		return error(parse_errors.join('\n'))
	}
	if annotations.len > 0 {
		for annotation in annotations { println(annotation) }
		return error('Workflow checks failed!')
	}
}
