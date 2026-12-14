// Public ownership integration control from tooling/xtaskworkspace/ownership_fixtures/positive.v.txt.
module check_xtaskworkspace
import tooling.xtaskworkspace
fn cargo() !xtaskworkspace.Metadata {
	return xtaskworkspace.Metadata{json_document: '{"packages":[]}'}
}
pub fn run() {
	metadata := xtaskworkspace.load_workspace_with(xtaskworkspace.metadata_command(cargo)) or { panic(err) }
	assert metadata.document().len == 15
	assert metadata.document().len == 15
	assert metadata.into_json() == '{"packages":[]}'
}
