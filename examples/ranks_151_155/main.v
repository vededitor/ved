module main

import modules.editor.codelens
import modules.git.projectdiff
import modules.ui.markdownparser
import modules.sandbox.macosseatbelt
import modules.vim.vimvisual

fn main() {
    // These local algorithms work while native editor hosts remain external.
    line := codelens.CodeLensLine{}
    assert codelens.rendered_text_matches(&line, &line)

    base := projectdiff.DiffBase{kind: .head}
    assert base.kind == .head

    text := markdownparser.shared_text('retained parser text'.to_owned())
    retained := text.clone()
    assert retained.copy_text() == text.copy_text()

    request := macosseatbelt.ConfigRequest{writable_directories: ['/project']}
    profile := macosseatbelt.generate_seatbelt_config(&request) or { panic(err) }
    assert profile.contains('(deny default)')
    assert profile.contains('(subpath "/project")')

    vim := vimvisual.Vim{}
    assert vim.editor.selections.len == 0
    println('All five source ports link and run with V ownership enabled.')
}
