// SPDX-License-Identifier: GPL-3.0-or-later
module editorrenderbench

import strings

pub fn indented_code_text(line_count int) string {
    assert line_count >= 0
    mut text := strings.new_builder(line_count * 40)
    for block in 0 .. line_count / 10 {
        text.write_string('export function component${block:04}() {\n')
        text.write_string('    const state = {\n        items: [],\n        selection: null,\n    };\n')
        text.write_string('    if (state.items.length > 0) {\n        for (const item of state.items) {\n')
        text.write_string('            console.log(item, state.selection);\n        }\n    }\n}\n')
    }
    return text.str()
}

pub fn jetbrains_editorconfig() string {
    mut content := strings.new_builder(160000)
    content.write_string('[*]\ncharset = utf-8\nend_of_line = lf\nindent_size = 4\nindent_style = space\ninsert_final_newline = true\nmax_line_length = 150\ntab_width = 4\ntrim_trailing_whitespace = false\n')
    for key_index in 0 .. 750 { content.write_string('ij_continuation_option_${key_index:04} = false\n') }
    for key_index in 0 .. 1500 { content.write_string('dotnet_diagnostic.ca${key_index:04}.severity = warning\n') }
    for key_index in 0 .. 750 { content.write_string('resharper_style_option_${key_index:04} = true\n') }
    sections := [
        '*.css',
        '*.feature',
        '*.less',
        '*.properties',
        '*.proto',
        '*.sass',
        '*.scss',
        '*.vue',
        '.editorconfig',
        '{*.ant,*.appxmanifest,*.axml,*.cscfg,*.csdef,*.disco,*.filelayout,*.fxml,*.jhm,*.jnlp,*.jrxml,*.manifest,*.myapp,*.nuspec,*.rng,*.stylecop,*.svcmap,*.tld,*.tps,*.wadcfgx,*.webref,*.wsdl,*.xml,*.xsd,*.xsl,*.xslt,*.xul,StyleCop.Cache}',
        '{*.ats,*.ts}',
        '{*.bash,*.sh,*.zsh}',
        '{*.cjs,*.js}',
        '{*.cjsx,*.coffee}',
        '{*.har,*.inputactions,*.jsb2,*.jsb3,*.json,.babelrc,.eslintrc,.stylelintrc,bowerrc,jest.config}',
        '{*.hcl,*.nomad}',
        '{*.htm,*.html,*.ng,*.sht,*.shtm,*.shtml}',
        '{*.markdown,*.md}',
        '{*.pb,*.textproto}',
        '{*.ps1,*.psd1,*.psm1}',
        '{*.tf,*.tfvars}',
        '{*.yaml,*.yml}',
        '*.js.map',
        '*.{appxmanifest,asax,ascx,aspx,axaml,build,cg,cginc,compute,cs,cshtml,dtd,fs,fsi,fsscript,fsx,hlsl,hlsli,hlslinc,master,ml,mli,nuspec,paml,razor,resw,resx,shader,skin,usf,ush,vb,xaml,xamlx,xoml,xsd}',
    ]
    for section_index, section in sections {
        content.write_string('\n[${section}]\nindent_size = 2\n')
        for key_index in 0 .. 40 { content.write_string('ij_section_${section_index:02}_option_${key_index:02} = false\n') }
    }
    return content.str()
}
