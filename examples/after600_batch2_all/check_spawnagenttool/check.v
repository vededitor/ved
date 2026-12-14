// Public ownership integration control from modules/agent/spawnagenttool/ownership_fixtures/positive.v.txt.
module check_spawnagenttool
import modules.agent.spawnagenttool
import sync.arc
pub fn run() {
 env := arc.new(spawnagenttool.Environment{})
 tool := arc.new(spawnagenttool.new(env.clone()))
 task := spawnagenttool.run(tool,spawnagenttool.ToolInput{},spawnagenttool.EventStream{})
 mut missing := spawnagenttool.MissingHost{}
 assert spawnagenttool.execute(task,mut missing).kind == .failure
 assert env.strong_count() == 1
}
