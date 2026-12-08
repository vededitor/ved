module main

import examples.after600_batch2_all.check_agentregistrystore
import examples.after600_batch2_all.check_sandboxsettings
import examples.after600_batch2_all.check_livekitclient
import examples.after600_batch2_all.check_uicallout
import examples.after600_batch2_all.check_codestralclient
import examples.after600_batch2_all.check_uilabel
import examples.after600_batch2_all.check_tserrorcountbench
import examples.after600_batch2_all.check_diagnosticset
import examples.after600_batch2_all.check_xtaskworkspace
import examples.after600_batch2_all.check_debugattachmodal
import examples.after600_batch2_all.check_askusertool
import examples.after600_batch2_all.check_sqlezbindable
import examples.after600_batch2_all.check_spawnagenttool
import examples.after600_batch2_all.check_rustanalyzerext
import examples.after600_batch2_all.check_sandboxdns
import examples.after600_batch2_all.check_gpuitextexample
import examples.after600_batch2_all.check_extensionworkflowrollout
import examples.after600_batch2_all.check_copilotresponses
import examples.after600_batch2_all.check_sqlezthreadsafe
import examples.after600_batch2_all.check_agentlegacythread

fn main() {
	check_agentregistrystore.run()
	check_sandboxsettings.run()
	check_livekitclient.run()
	check_uicallout.run()
	check_codestralclient.run()
	check_uilabel.run()
	check_tserrorcountbench.run()
	check_diagnosticset.run()
	check_xtaskworkspace.run()
	check_debugattachmodal.run()
	check_askusertool.run()
	check_sqlezbindable.run()
	check_spawnagenttool.run()
	check_rustanalyzerext.run()
	check_sandboxdns.run()
	check_gpuitextexample.run()
	check_extensionworkflowrollout.run()
	check_copilotresponses.run()
	check_sqlezthreadsafe.run()
	check_agentlegacythread.run()
	println('All 20 public ownership integration controls passed')
}
