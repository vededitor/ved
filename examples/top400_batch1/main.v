module main
import modules.sandbox.linuxsandbox
import modules.agent.edit_prediction.predictioncli
import modules.ui.uiscrollbar
import modules.agent.acp.acpconnection
import modules.project.devcontainerclient
import modules.vim.vimsearch
import modules.llm.providers.openairesponses
import modules.agent.threadworktreearchive
import modules.ui.commandpalette
import modules.workspace.workspacedock
fn main() {
    absent := linuxsandbox.optional_field('-'.to_owned())
    assert absent.len == 0
    assert predictioncli.TeacherBackend.gpt55.model_name() == 'gpt-5.5'
    assert uiscrollbar.visibility_for_autohide().set_delta(1, false).kind == .hidden
    models := acpconnection.AgentModelList{}
    assert models.is_empty()
    content := devcontainerclient.SettingsContent{}
    settings := devcontainerclient.settings_from_content(&content)
    assert !settings.use_podman
    assert vimsearch.Direction.next.opposite() == .previous
    text := openairesponses.shared_text('owned'.to_owned())
    assert *text.get() == 'owned'
    drop_owned(text)
    assert threadworktreearchive.archived_worktree_ref_name(7) == 'refs/archived-worktrees/7'
    assert commandpalette.placeholder_text() == 'Execute a command...'
    assert workspacedock.DockPosition.bottom.axis() == .vertical
    assert workspacedock.DockPosition.bottom.label() == 'Bottom'
    println('top400 batch1 smoke passed')
}
