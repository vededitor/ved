// Public ownership integration control from tooling/extensionworkflowrollout/ownership_fixtures/positive.v.txt.
module check_extensionworkflowrollout
import tooling.extensionworkflowrollout
pub fn run() {
 ci := extensionworkflowrollout.Output{expression: 'ci'}
 shared := extensionworkflowrollout.Output{expression: 'shared'}
 assert ci.reference() == 'ci'
 assert ci.reference() == 'ci'
 step := extensionworkflowrollout.sync_workflow_files(ci, shared)
 assert step.env['REMOVED_CI'] == 'ci'
}
