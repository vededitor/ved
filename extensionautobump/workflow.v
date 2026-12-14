// Zed tooling/xtask/src/tasks/workflows/extension_auto_bump.rs.
module extensionautobump
// Generates a workflow that triggers on push to main, detects changed extensions
// in the extensions/ directory, and invokes the extension_bump reusable workflow
// for each changed extension via a matrix strategy.
// This produces workflow data only; does not install or execute a workflow.
pub struct DetectJob {
pub:
	name string
	repository_owner_guard bool = true
	runner string
	timeout_minutes int = 5
	fetch_depth int = 2
	step_id string = 'detect'
	script string
	output string = r'${{ steps.detect.outputs.changed_extensions }}'
}
pub struct BumpJob {
pub:
	name string
	needs string
	condition string
	write_permissions []string
	fail_fast bool
	// TODO: Remove the limit. We currently need this to workaround the concurrency group issue
	// where different matrix jobs would be placed in the same concurrency group and thus cancelled.
	max_parallel int = 1
	matrix_expression string
	uses_local string = '.github/workflows/extension_bump.yml'
	working_directory string = r'${{ matrix.extension }}'
	force_bump bool
	with_app_secrets bool = true
}
pub struct Workflow {
pub:
	minimal_permissions bool = true
	push_branch string = 'main'
	push_paths []string
	concurrency string
	detect DetectJob
	bump BumpJob
}
// The sibling generator supplies its shared changed-extensions script,
// named job IDs, runner label and concurrency expression.
pub fn detect_changed_extensions(name string,runner string,detect_script &string) DetectJob {
	preamble := 'COMPARE_REV="\$(git rev-parse HEAD~1)"\nCHANGED_FILES="\$(git diff --name-only "\$COMPARE_REV" "\$GITHUB_SHA")"\n'
	filter_newly_added := '# Filter out newly added extensions\nFILTERED="[]"\nfor ext in \$(echo "\$EXTENSIONS_JSON" | jq -r \'.[]\'); do\n    if git show HEAD~1:"\$ext/extension.toml" >/dev/null 2>&1; then\n        FILTERED=\$(echo "\$FILTERED" | jq -c --arg e "\$ext" \'. + [\$e]\')\n    fi\ndone\necho "changed_extensions=\$FILTERED" >> "\$GITHUB_OUTPUT"\n'
	return DetectJob{name:name,runner:runner,script:preamble+*detect_script+filter_newly_added}
}
pub fn bump_extension_versions(name string,detect &DetectJob) BumpJob {
	expression:='$'+'{{ fromJson(needs.${detect.name}.outputs.changed_extensions) }}'
	return BumpJob{name:name,needs:detect.name.clone(),condition:"needs.${detect.name}.outputs.changed_extensions != '[]'",write_permissions:['contents','issues','pull_requests','actions'],matrix_expression:expression}
}
pub fn extension_auto_bump(detect_name string,bump_name string,runner string,concurrency string,detect_script &string) Workflow {
	detect:=detect_changed_extensions(detect_name,runner,detect_script)
	bump:=bump_extension_versions(bump_name,&detect)
	return Workflow{push_paths:['extensions/**','!extensions/test-extension/**','!extensions/workflows/**','!extensions/*.md'],concurrency:concurrency,detect:detect,bump:bump}
}
