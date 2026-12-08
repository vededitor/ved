// Public ownership integration control from askusertool/ownership_fixtures/positive.v.txt.
module check_askusertool
import askusertool
import sync.arc
pub fn run() {
 options := ['a','b']
 assert askusertool.build_schema(&options,false).properties.len == 1
 assert askusertool.build_schema(&options,true).properties.len == 2
 tool := arc.new(askusertool.AskUserTool{})
 task := askusertool.run(tool.clone(),askusertool.ToolInput{},askusertool.EventStream{})
 mut missing := askusertool.MissingHost{}
 assert askusertool.execute(task,mut missing).kind == .failure
 assert tool.strong_count() == 1
}
