// Public ownership integration control from modules/debugger/debugattachmodal/ownership_fixtures/positive.v.txt.
module check_debugattachmodal
import modules.debugger.debugattachmodal as attach
import sync.arc
pub fn run() {
	candidates := arc.new([attach.new_candidate(1, 'example'.clone(), ['app'.clone()])])
	mut delegate := attach.new_delegate(attach.WeakWorkspace{}, attach.attach_to_process(attach.DebugConfig{}), candidates.clone())
	first := delegate.placeholder_text()
	second := delegate.placeholder_text()
	assert *first.get() == *second.get()
	assert candidates.get().len == 1
	query := 'example'.clone()
	task := delegate.update_matches(query, attach.WeakPicker{id: 9})
	assert task.query == 'example' && task.target.id == 9
}
