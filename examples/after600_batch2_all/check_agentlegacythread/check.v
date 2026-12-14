// Public ownership integration control from modules/agent/agentlegacythread/ownership_fixtures/positive.v.txt.
module check_agentlegacythread
import modules.agent.agentlegacythread as legacy
import modules.llm.languagemodelcore as model
pub fn run() {
	summary := model.shared_string('summary')
	saved := legacy.LegacySerializedThread{summary: summary.clone(), messages: [legacy.LegacySerializedMessage{id: 1, text: 'hello'.clone()}]}
	current := saved.upgrade()
	assert *summary.borrow() == *current.summary.borrow()
	assert current.version == legacy.version && current.messages[0].segments[0].text == 'hello'
	assert summary.strong_count() == 2
}
