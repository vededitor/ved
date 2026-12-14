// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/settings_ui/src/pages/skill_creator.rs lines 957–1230.
module skillcreatorpage

import modules.extensions.wasmhostv080 as api

const max_http_error_bytes = 2048
// Rust str::trim uses the Unicode White_Space property, not ASCII whitespace.
const skill_whitespace = '\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'
const github_token_variable = 'GITHUB_TOKEN'

pub struct FetchSkillTask implements Owned {
mut:
	http api.Handle @[required]
	raw_url string
	github_token []string
	requests []FetchSkillUrlTask
	errors []api.Failure
	maximum int
	retried bool
	done bool
}

pub fn fetch_imported_skill_from_url(http api.Handle, url string, mut host ImportHost) FetchSkillTask {
	mut token := ?string(none)
	if value := host.env_var(&github_token_variable) {
		trimmed := value.trim(skill_whitespace)
		if trimmed.len > 0 { token = trimmed }
	}
	return fetch_imported_skill_from_url_with_github_token(http, url, token, mut host)
}

pub fn fetch_imported_skill_from_url_with_github_token(http api.Handle, url string, token ?string, mut host ImportHost) FetchSkillTask {
	mut task := FetchSkillTask{http: http, maximum: host.max_skill_file_size()}
	if value := token { task.github_token << value.clone() }
	task.raw_url = github_raw_url(&url, mut host) or {
		task.errors << api.failure_from(err)
		return task
	}
	task.requests << fetch_skill_url(task.http.clone(), &task.raw_url, none, mut host)
	return task
}

pub fn (mut task FetchSkillTask) poll(mut host ImportHost) api.NativePoll[ImportedSkill] {
	if task.done { panic('polled a completed skill import') }
	if task.errors.len > 0 {
		task.done = true
		return api.native_failed[ImportedSkill](task.errors.pop())
	}
	for {
		mut request := task.requests.pop()
		mut response := request.poll(mut host)
		if response.state == .pending {
			task.requests << request
			return api.native_pending[ImportedSkill]()
		}
		drop_owned(request)
		if response.state == .failed {
			task.done = true
			return api.native_failed[ImportedSkill](response.take_error())
		}
		body := response.take()
		if body.status == 404 && task.github_token.len > 0 && !task.retried {
			task.retried = true
			task.requests << fetch_skill_url(task.http.clone(), &task.raw_url, task.github_token[0].clone(), mut host)
			continue
		}
		task.done = true
		if body.status < 200 || body.status >= 300 {
			return api.native_failed[ImportedSkill](github_fetch_error(body.status, &body.bytes, mut host))
		}
		if body.bytes.len > task.maximum {
			return api.native_failed[ImportedSkill](api.failure('SKILL.md file exceeds maximum size of ${task.maximum / 1024}KB'))
		}
		content := host.decode_skill_utf8(body.bytes) or {
			return api.native_failed[ImportedSkill](import_context('GitHub response was not valid UTF-8', api.failure_from(err)))
		}
		skill := parse_imported_skill(&content, &task.raw_url, mut host) or {
			return api.native_failed[ImportedSkill](api.failure_from(err))
		}
		return api.native_ready[ImportedSkill](skill)
	}
	return api.native_pending[ImportedSkill]()
}

pub struct FetchSkillUrlTask implements Owned {
mut:
	raw_url string
	authenticated bool
	maximum int
	status u16
	sending []api.Job[SkillHttpResponse]
	reading []api.Job[[]u8]
	errors []api.Failure
	done bool
}

pub fn fetch_skill_url(http api.Handle, raw_url &string, github_token ?string, mut host ImportHost) FetchSkillUrlTask {
	// When sending the GitHub token, don't follow redirects: whether an
	// `Authorization` header survives a cross-origin redirect depends on the
	// underlying `HttpClient` implementation, and a redirect away from
	// raw.githubusercontent.com must never carry the user's token with it.
	// Authenticated raw.githubusercontent.com responses are served directly,
	// so a redirect on that path is unexpected anyway.
	authenticated := github_token != none
	policy := if authenticated { SkillRedirectPolicy.no_follow } else { SkillRedirectPolicy.follow_all }
	authorization := if value := github_token { ?string('Bearer ${value}') } else { none }
	mut task := FetchSkillUrlTask{raw_url: raw_url.clone(), authenticated: authenticated, maximum: host.max_skill_file_size()}
	request := host.build_get(raw_url, policy, authorization) or {
		task.errors << api.failure_from(err)
		return task
	}
	task.sending << host.send_skill_request(http, request)
	return task
}

pub fn (mut task FetchSkillUrlTask) poll(mut host ImportHost) api.NativePoll[SkillHttpBody] {
	if task.done { panic('polled a completed skill request') }
	if task.errors.len > 0 {
		task.done = true
		return api.native_failed[SkillHttpBody](task.errors.pop())
	}
	if task.sending.len > 0 {
		mut sending := task.sending.pop()
		mut result := sending.poll()
		if result.state == .pending {
			task.sending << sending
			return api.native_pending[SkillHttpBody]()
		}
		drop_owned(sending)
		if result.state == .failed {
			task.done = true
			return api.native_failed[SkillHttpBody](import_context('failed to fetch ${task.raw_url}', result.take_error()))
		}
		response := result.take()
		task.status = response.status
		if task.authenticated && response.status >= 300 && response.status < 400 {
			task.done = true
			return api.native_failed[SkillHttpBody](api.failure('GitHub returned an unexpected redirect (${response.status}) for the authenticated request to ${task.raw_url}'))
		}
		task.reading << host.read_skill_body(response, u64(task.maximum) + 1)
	}
	mut reading := task.reading.pop()
	mut result := reading.poll()
	if result.state == .pending {
		task.reading << reading
		return api.native_pending[SkillHttpBody]()
	}
	drop_owned(reading)
	task.done = true
	if result.state == .failed {
		return api.native_failed[SkillHttpBody](import_context('failed to read response body', result.take_error()))
	}
	return api.native_ready[SkillHttpBody](SkillHttpBody{status: task.status, bytes: result.take()})
}

pub fn github_fetch_error(status u16, body &[]u8, mut host ImportHost) api.Failure {
	mut message := if status == 404 {
		'GitHub returned 404 while fetching the skill; no repository exists at this URL, or it is private'.to_owned()
	} else { 'GitHub returned ${status} while fetching the skill' }
	response := truncated_response_body_for_error(body, mut host)
	if response.len > 0 { message += ': ${response}' }
	return api.failure(message)
}

pub fn is_supported_skill_url(input &string, mut host ImportHost) bool {
	github_raw_url(input, mut host) or { return false }
	return true
}

pub fn github_raw_url(input &string, mut host ImportHost) !string {
	trimmed := input.trim(skill_whitespace)
	url := host.parse_url(&trimmed) or { return import_context('Enter a valid GitHub URL', api.failure_from(err)) }
	if url.scheme != 'https' { return api.failure('GitHub skill URLs must use https://') }
	hostname := url.host or { return api.failure('Enter a valid GitHub URL') }
	if !url.hierarchical { return api.failure('Enter a valid GitHub URL') }
	match hostname {
		'github.com' { return github_blob_raw_url(&url.path_segments) }
		'raw.githubusercontent.com' {
			ensure_markdown_path(&url.path_segments)!
			return url.canonical.clone()
		}
		else { return api.failure('Paste a GitHub .md URL') }
	}
}

pub fn github_blob_raw_url(segments &[]string) !string {
	if segments.len < 4 || unsafe { segments[2] } != 'blob' {
		return api.failure('Paste a GitHub blob URL that points to a .md file')
	}
	file_path := unsafe { (*segments)[4..] }
	ensure_markdown_path(&file_path)!
	return 'https://raw.githubusercontent.com/${unsafe { segments[0] }}/${unsafe { segments[1] }}/${unsafe { segments[3] }}/${file_path.join('/')}'
}

pub fn ensure_markdown_path(segments &[]string) ! {
	if segments.len == 0 { return api.failure('Paste a GitHub .md URL') }
	name := unsafe { &segments[segments.len - 1] }
	if !name.to_lower_ascii().ends_with('.md') {
		return api.failure('Paste a GitHub URL that points to a .md file')
	}
}

pub fn parse_imported_skill(content &string, source_url &string, mut host ImportHost) !ImportedSkill {
	if content.trim_left(skill_whitespace).starts_with('---') {
		parsed := host.parse_skill_file(content)!
		return ImportedSkill{name: parsed.name.clone(), description: parsed.description.clone(), body: parsed.body.trim(skill_whitespace), disable_model_invocation: parsed.disable_model_invocation}
	}
	return ImportedSkill{
		name: derived_skill_name_from_url(source_url, mut host) or { 'imported-skill'.to_owned() }
		description: derived_description_from_markdown(content, mut host) or { ''.to_owned() }
		body: content.trim(skill_whitespace)
	}
}

pub fn derived_skill_name_from_url(source_url &string, mut host ImportHost) ?string {
	url := host.parse_url(source_url) or { return none }
	if !url.hierarchical || url.path_segments.len == 0 { return none }
	name := url.path_segments[url.path_segments.len - 1].clone()
	mut stem := name.clone()
	if dot := name.last_index('.') {
		if name[dot + 1..].to_lower_ascii() == 'md' { stem = name[..dot] }
	}
	return host.slugify_skill_name(&stem)
}

pub fn truncated_response_body_for_error(body &[]u8, mut host ImportHost) string {
	text := host.skill_utf8_lossy(body).trim(skill_whitespace)
	if text.len <= max_http_error_bytes { return text.clone() }
	mut end := max_http_error_bytes
	for end > 0 && text[end] & 0xc0 == 0x80 { end-- }
	return '${text[..end].trim_right(skill_whitespace)}…'
}

pub fn derived_description_from_markdown(content &string, mut host ImportHost) ?string {
	for line in content.split('\n') {
		trimmed := line.trim(skill_whitespace)
		if trimmed.len == 0 || trimmed == '---' { continue }
		text := trimmed.trim_left('#').trim(skill_whitespace)
		if text.len > 0 { return truncate_description(&text, mut host) }
	}
	return none
}

pub fn truncate_description(description &string, mut host ImportHost) string {
	return host.truncate_skill_description(description, host.max_skill_description_len()).trim(skill_whitespace)
}

pub struct WorktreeWriteTask implements Owned {
mut:
	project api.Handle @[required]
	worktree api.Handle @[required]
	name string
	description string
	body string
	disable_model_invocation bool
	relative_file []api.Handle
	absolute_directory []ImportedSkillPath
	absolute_file []ImportedSkillPath
	checking []api.Job[SkillPathExistence]
	writing []api.Job[api.Unit]
	errors []api.Failure
	done bool
}

pub fn write_skill_to_worktree(project api.Handle, worktree api.Handle, name string, description string, body string, disable bool, mut host WorktreeHost) WorktreeWriteTask {
	mut task := WorktreeWriteTask{project: project, worktree: worktree, name: name, description: description, body: body, disable_model_invocation: disable}
	task.initialize(mut host) or { task.errors << api.failure_from(err) }
	return task
}

fn (mut task WorktreeWriteTask) initialize(mut host WorktreeHost) ! {
	base_name := host.project_skills_relative_path()
	defer { drop_owned(base_name) }
	base := host.skill_relative_path(&base_name)!
	defer { drop_owned(base) }
	name := host.skill_relative_path(&task.name)!
	defer { drop_owned(name) }
	directory := host.join_skill_relative_path(&base, &name)
	defer { drop_owned(directory) }
	file_name := host.skill_file_name()
	defer { drop_owned(file_name) }
	file := host.skill_relative_path(&file_name)!
	defer { drop_owned(file) }
	relative := host.join_skill_relative_path(&directory, &file)
	absolute := host.absolutize_skill_path(&task.worktree, &directory)
	checking := host.host_skill_path_is_dir(task.project.clone(), absolute.clone()) or {
		drop_owned(relative)
		drop_owned(absolute)
		return api.failure("You can't create skills in a project someone shared with you.")
	}
	task.relative_file << relative
	task.absolute_directory << absolute
	task.checking << checking
}

pub fn (mut task WorktreeWriteTask) poll(mut host WorktreeHost) api.NativePoll[ImportedSkillPath] {
	if task.done { panic('polled a completed skill write') }
	if task.errors.len > 0 {
		task.done = true
		return api.native_failed[ImportedSkillPath](task.errors.pop())
	}
	if task.checking.len > 0 {
		mut checking := task.checking.pop()
		mut result := checking.poll()
		if result.state == .pending {
			task.checking << checking
			return api.native_pending[ImportedSkillPath]()
		}
		drop_owned(checking)
		if result.state == .failed {
			task.done = true
			return api.native_failed[ImportedSkillPath](import_context('failed to check whether ${task.absolute_directory[0].display} already exists', result.take_error()))
		}
		exists := result.take()
		if exists.present {
			task.done = true
			return api.native_failed[ImportedSkillPath](host.existing_skill_path_error(&task.name, &task.absolute_directory[0], exists.is_directory))
		}
		content := host.format_skill_file(&task.name, &task.description, &task.body, task.disable_model_invocation) or {
			task.done = true
			return api.native_failed[ImportedSkillPath](api.failure_from(err))
		}
		relative := task.relative_file.pop()
		task.absolute_file << host.absolutize_skill_path(&task.worktree, &relative)
		task.writing << host.create_skill_entry(task.worktree.clone(), relative, false, content.bytes())
	}
	mut writing := task.writing.pop()
	mut result := writing.poll()
	if result.state == .pending {
		task.writing << writing
		return api.native_pending[ImportedSkillPath]()
	}
	drop_owned(writing)
	task.done = true
	if result.state == .failed {
		return api.native_failed[ImportedSkillPath](import_context('failed to write ${task.absolute_file[0].display}', result.take_error()))
	}
	return api.native_ready[ImportedSkillPath](task.absolute_file.pop())
}
