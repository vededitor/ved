// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

pub fn (command &Command) display(host &Host) string {
	formats := host.formats()
	match command.kind {
		.read { return 'read' }
		.load_project { return 'load-project' }
		.context {
			types := command.context.context_types()
			mut result := 'context --type=' + join_text(&types, ',')
			if command.context.force { result += ' --force' }
			return result
		}
		.format_prompt {
			return 'format-prompt --provider=${command.prompt.provider.display(formats)}'
		}
		.predict, .score {
			mut result := if command.kind == .predict { 'predict' } else { 'score' }
			if provider := command.predict.provider {
				result += ' --provider=${provider.display(formats)}'
			}
			return result
		}
		.eval {
			mut result := 'eval'
			if command.eval.context_only { result += ' --context-only' }
			if command.eval.context_types.len > 0 {
				result += ' --type=' + join_text(&command.eval.context_types, ',')
			}
			if command.eval.related_context_limit != host.constants().eval_related_context_limit {
				result += ' --related-context-limit=${command.eval.related_context_limit}'
			}
			if provider := command.eval.predict.provider {
				result += ' --provider=${provider.display(formats)}'
			}
			return result
		}
		.parse_output { return 'parse-output' }
		.distill { return 'distill' }
		.synthesize { return 'synthesize --repos ' + join_text(&command.synthesize.repos, ' ') }
		.clean { return 'clean' }
		.split_commit { return 'split-commit' }
		.truncate_patch { return 'truncate-patch' }
		.split { return 'split' }
		.filter_languages { return 'filter-languages' }
		.import_batch {
			return 'import-batch --batch-ids ' + join_text(&command.import_batch.batch_ids, ' ')
		}
		.qa { return 'qa' }
		.repair { return 'repair' }
		.print_zeta_formats { return 'print-zeta-formats' }
	}
}
