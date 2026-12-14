// Public ownership integration control from modules/project/agentregistrystore/ownership_fixtures/positive.v.txt.
module check_agentregistrystore
import modules.project.agentregistrystore as registry
import sync.arc

pub fn run() {
	fs := arc.new(registry.Fs{})
	http := arc.new(registry.HttpClient{})
	mut store := registry.new_store(fs.clone(), http.clone(), 1, true)
	assert fs.strong_count() == 2 && http.strong_count() == 2
	metadata := registry.RegistryAgentMetadata{id: 'agent'.to_owned(), name: 'Agent'.to_owned()}
	agent := registry.RegistryAgent(registry.RegistryNpxAgent{metadata_value: metadata, package: 'agent'})
	{
		borrowed := agent.name()
		assert *borrowed == 'Agent'
	}
	store.set_agents([agent])
	{
		view := store.agents()
		assert view.len == 1
		id := 'agent'
		found := store.agent(&id) or { panic('agent missing') }
		assert *found.id() == 'agent'
	}
	job := store.refresh(false, 0) or { panic('job missing') }
	assert fs.strong_count() == 3 && http.strong_count() == 3
	_ = job
	assert store.is_fetching()
}
