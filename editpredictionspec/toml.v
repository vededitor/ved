module editpredictionspec

import toml
import json2
import strings

// TOML and serde are external dependencies. This narrow codec preserves all
// FrontMatter fields and defaults, ignoring unknown fields just as serde does.
fn encode_front_matter['a](front &FrontMatterView['a]) string {
	mut output := strings.new_builder(128)
	output.writeln('repository_url = ${json2.encode(front.repository_url.clone())}')
	output.writeln('revision = ${json2.encode(front.revision.clone())}')
	if front.tags.len > 0 {
		output.write_string('tags = [')
		for index in 0 .. front.tags.len {
			if index > 0 { output.write_string(', ') }
			output.write_string(json2.encode((*front.tags)[index].clone()))
		}
		output.writeln(']')
	}
	if front.uncommitted_diff_requires_edit_history_rollback {
		output.writeln('uncommitted_diff_requires_edit_history_rollback = true')
	}
	return output.str()
}

fn decode_front_matter(text &string) !FrontMatter {
	document := toml.parse_text(text.clone())!
	root := document.to_any()
	repository := front_field(&root, 'repository_url')
	revision := front_field(&root, 'revision')
	repository_text := if repository is string { repository.clone() } else { return error('missing repository_url') }
	revision_text := if revision is string { revision.clone() } else { return error('missing revision') }
	mut tags := []string{}
	items := front_field(&root, 'tags')
	if items is []toml.Any {
		for item in items {
			if item is string { tags << item.clone() } else { return error('tags must be strings') }
		}
	} else if items !is toml.Null { return error('tags must be an array') }
	mut rollback := false
	flag := front_field(&root, 'uncommitted_diff_requires_edit_history_rollback')
	if flag is bool { rollback = flag } else if flag !is toml.Null { return error('rollback must be a boolean') }
	return FrontMatter{repository_text, revision_text, tags, rollback}
}

fn clone_any(value &toml.Any) toml.Any {
	match value {
		string { return value.clone() }
		[]toml.Any {
			mut result := []toml.Any{}
			for item in value { result << clone_any(&item) }
			return result
		}
		map[string]toml.Any {
			mut result := map[string]toml.Any{}
			for key, item in value { result[key.clone()] = clone_any(&item) }
			return result
		}
		else { return *value }
	}
}

fn front_field(root &toml.Any, key string) toml.Any {
	if root is map[string]toml.Any {
		for name, item in root { if name == key { return clone_any(&item) } }
	}
	return toml.Null{}
}
