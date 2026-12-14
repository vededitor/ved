// SPDX-License-Identifier: GPL-3.0-or-later
// Exact static association data from crates/theme/src/icon_theme.rs.
module icontheme

pub fn file_stem_associations() []Association {
	return [
		Association{key: 'docker', values: ['Containerfile', 'Dockerfile', '.dockerignore']},
		Association{key: 'ruby', values: ['Podfile']},
		Association{key: 'heroku', values: ['Procfile']},
	]
}

pub fn file_suffix_associations() []Association {
	return [
		Association{key: 'astro', values: ['astro']},
		Association{key: 'audio', values: ['aac', 'flac', 'm4a', 'mka', 'mp3', 'ogg', 'opus', 'wav', 'wma', 'wv']},
		Association{key: 'backup', values: ['bak']},
		Association{key: 'ballerina', values: ['bal']},
		Association{key: 'bicep', values: ['bicep']},
		Association{key: 'bun', values: ['lockb']},
		Association{key: 'c', values: ['c', 'h']},
		Association{key: 'cairo', values: ['cairo']},
		Association{key: 'code', values: ['handlebars', 'metadata', 'rkt', 'scm']},
		Association{key: 'coffeescript', values: ['coffee']},
		Association{key: 'cpp', values: ['c++', 'h++', 'cc', 'cpp', 'cppm', 'cxx', 'hh', 'hpp', 'hxx', 'inl', 'ixx']},
		Association{key: 'crystal', values: ['cr', 'ecr']},
		Association{key: 'csharp', values: ['cs']},
		Association{key: 'csproj', values: ['csproj']},
		Association{key: 'css', values: ['css', 'pcss', 'postcss']},
		Association{key: 'cue', values: ['cue']},
		Association{key: 'dart', values: ['dart']},
		Association{key: 'diff', values: ['diff']},
		Association{key: 'docker', values: ['docker-compose.yml', 'docker-compose.yaml', 'compose.yml', 'compose.yaml']},
		Association{key: 'document', values: ['doc', 'docx', 'mdx', 'odp', 'ods', 'odt', 'pdf', 'ppt', 'pptx', 'rtf', 'txt', 'xls', 'xlsx']},
		Association{key: 'editorconfig', values: ['editorconfig']},
		Association{key: 'elixir', values: ['eex', 'ex', 'exs', 'heex', 'leex', 'neex']},
		Association{key: 'elm', values: ['elm']},
		Association{key: 'erlang', values: ['Emakefile', 'app.src', 'erl', 'escript', 'hrl', 'rebar.config', 'xrl', 'yrl']},
		Association{key: 'eslint', values: ['eslint.config.cjs', 'eslint.config.cts', 'eslint.config.js', 'eslint.config.mjs', 'eslint.config.mts', 'eslint.config.ts', 'eslintrc', 'eslintrc.js', 'eslintrc.json']},
		Association{key: 'font', values: ['otf', 'ttf', 'woff', 'woff2']},
		Association{key: 'fsharp', values: ['fs']},
		Association{key: 'fsproj', values: ['fsproj']},
		Association{key: 'gitlab', values: ['gitlab-ci.yml', 'gitlab-ci.yaml']},
		Association{key: 'gleam', values: ['gleam']},
		Association{key: 'go', values: ['go', 'mod', 'work']},
		Association{key: 'graphql', values: ['gql', 'graphql', 'graphqls']},
		Association{key: 'haskell', values: ['hs']},
		Association{key: 'hcl', values: ['hcl']},
		Association{key: 'helm', values: ['helmfile.yaml', 'helmfile.yml', 'Chart.yaml', 'Chart.yml', 'Chart.lock', 'values.yaml', 'values.yml', 'requirements.yaml', 'requirements.yml', 'tpl']},
		Association{key: 'html', values: ['htm', 'html']},
		Association{key: 'image', values: ['avif', 'bmp', 'gif', 'heic', 'heif', 'ico', 'j2k', 'jfif', 'jp2', 'jpeg', 'jpg', 'jxl', 'png', 'psd', 'qoi', 'svg', 'tiff', 'webp']},
		Association{key: 'ipynb', values: ['ipynb']},
		Association{key: 'java', values: ['java']},
		Association{key: 'javascript', values: ['cjs', 'js', 'mjs']},
		Association{key: 'json', values: ['json', 'jsonc']},
		Association{key: 'julia', values: ['jl']},
		Association{key: 'kdl', values: ['kdl']},
		Association{key: 'kotlin', values: ['kt']},
		Association{key: 'lock', values: ['lock']},
		Association{key: 'log', values: ['log']},
		Association{key: 'lua', values: ['lua']},
		Association{key: 'luau', values: ['luau']},
		Association{key: 'markdown', values: ['markdown', 'md']},
		Association{key: 'metal', values: ['metal']},
		Association{key: 'nim', values: ['nim', 'nims', 'nimble']},
		Association{key: 'nix', values: ['nix']},
		Association{key: 'ocaml', values: ['ml', 'mli', 'mlx']},
		Association{key: 'odin', values: ['odin']},
		Association{key: 'php', values: ['php']},
		Association{key: 'prettier', values: ['prettier.config.cjs', 'prettier.config.js', 'prettier.config.mjs', 'prettierignore', 'prettierrc', 'prettierrc.cjs', 'prettierrc.js', 'prettierrc.json', 'prettierrc.json5', 'prettierrc.mjs', 'prettierrc.toml', 'prettierrc.yaml', 'prettierrc.yml']},
		Association{key: 'prisma', values: ['prisma']},
		Association{key: 'puppet', values: ['pp']},
		Association{key: 'python', values: ['py']},
		Association{key: 'r', values: ['r', 'R']},
		Association{key: 'react', values: ['cjsx', 'ctsx', 'jsx', 'mjsx', 'mtsx', 'tsx']},
		Association{key: 'roc', values: ['roc']},
		Association{key: 'ruby', values: ['rb']},
		Association{key: 'rust', values: ['rs']},
		Association{key: 'sass', values: ['sass', 'scss']},
		Association{key: 'scala', values: ['scala', 'sc']},
		Association{key: 'settings', values: ['conf', 'ini']},
		Association{key: 'solidity', values: ['sol']},
		Association{key: 'storage', values: ['accdb', 'csv', 'dat', 'db', 'dbf', 'dll', 'fmp', 'fp7', 'frm', 'gdb', 'ib', 'ldf', 'mdb', 'mdf', 'myd', 'myi', 'pdb', 'psv', 'RData', 'rdata', 'sav', 'sdf', 'sql', 'sqlite', 'ssv', 'tsv']},
		Association{key: 'stylelint', values: ['stylelint.config.cjs', 'stylelint.config.js', 'stylelint.config.mjs', 'stylelintignore', 'stylelintrc', 'stylelintrc.cjs', 'stylelintrc.js', 'stylelintrc.json', 'stylelintrc.mjs', 'stylelintrc.yaml', 'stylelintrc.yml']},
		Association{key: 'surrealql', values: ['surql']},
		Association{key: 'svelte', values: ['svelte']},
		Association{key: 'swift', values: ['swift']},
		Association{key: 'tcl', values: ['tcl']},
		Association{key: 'template', values: ['hbs', 'plist', 'xml']},
		Association{key: 'terminal', values: ['bash', 'bash_aliases', 'bash_login', 'bash_logout', 'bash_profile', 'bashrc', 'brushrc', 'fish', 'nu', 'profile', 'ps1', 'sh', 'zlogin', 'zlogout', 'zprofile', 'zsh', 'zsh_aliases', 'zsh_histfile', 'zsh_history', 'zshenv', 'zshrc']},
		Association{key: 'terraform', values: ['tf', 'tfvars']},
		Association{key: 'toml', values: ['toml']},
		Association{key: 'typescript', values: ['cts', 'mts', 'ts']},
		Association{key: 'v', values: ['v', 'vsh', 'vv']},
		Association{key: 'vcs', values: ['COMMIT_EDITMSG', 'EDIT_DESCRIPTION', 'MERGE_MSG', 'NOTES_EDITMSG', 'TAG_EDITMSG', 'gitattributes', 'gitignore', 'gitkeep', 'gitmodules']},
		Association{key: 'vbproj', values: ['vbproj']},
		Association{key: 'video', values: ['avi', 'm4v', 'mkv', 'mov', 'mp4', 'webm', 'wmv']},
		Association{key: 'vs_sln', values: ['sln']},
		Association{key: 'vs_suo', values: ['suo']},
		Association{key: 'vue', values: ['vue']},
		Association{key: 'vyper', values: ['vy', 'vyi']},
		Association{key: 'wgsl', values: ['wgsl']},
		Association{key: 'yaml', values: ['yaml', 'yml']},
		Association{key: 'zig', values: ['zig']},
	]
}

/// A mapping of a file type identifier to its corresponding icon.
pub fn file_icon_paths() map[string]string {
	return {
		'astro': 'icons/file_icons/astro.svg'
		'audio': 'icons/file_icons/audio.svg'
		'ballerina': 'icons/file_icons/ballerina.svg'
		'bicep': 'icons/file_icons/file.svg'
		'bun': 'icons/file_icons/bun.svg'
		'c': 'icons/file_icons/c.svg'
		'cairo': 'icons/file_icons/cairo.svg'
		'code': 'icons/file_icons/code.svg'
		'coffeescript': 'icons/file_icons/coffeescript.svg'
		'cpp': 'icons/file_icons/cpp.svg'
		'crystal': 'icons/file_icons/file.svg'
		'csharp': 'icons/file_icons/file.svg'
		'csproj': 'icons/file_icons/file.svg'
		'css': 'icons/file_icons/css.svg'
		'cue': 'icons/file_icons/file.svg'
		'dart': 'icons/file_icons/dart.svg'
		'default': 'icons/file_icons/file.svg'
		'diff': 'icons/file_icons/diff.svg'
		'docker': 'icons/file_icons/docker.svg'
		'document': 'icons/file_icons/book.svg'
		'editorconfig': 'icons/file_icons/editorconfig.svg'
		'elixir': 'icons/file_icons/elixir.svg'
		'elm': 'icons/file_icons/elm.svg'
		'erlang': 'icons/file_icons/erlang.svg'
		'eslint': 'icons/file_icons/eslint.svg'
		'font': 'icons/file_icons/font.svg'
		'fsharp': 'icons/file_icons/fsharp.svg'
		'fsproj': 'icons/file_icons/file.svg'
		'gitlab': 'icons/file_icons/gitlab.svg'
		'gleam': 'icons/file_icons/gleam.svg'
		'go': 'icons/file_icons/go.svg'
		'graphql': 'icons/file_icons/graphql.svg'
		'haskell': 'icons/file_icons/haskell.svg'
		'hcl': 'icons/file_icons/hcl.svg'
		'helm': 'icons/file_icons/helm.svg'
		'heroku': 'icons/file_icons/heroku.svg'
		'html': 'icons/file_icons/html.svg'
		'image': 'icons/file_icons/image.svg'
		'ipynb': 'icons/file_icons/jupyter.svg'
		'java': 'icons/file_icons/java.svg'
		'javascript': 'icons/file_icons/javascript.svg'
		'json': 'icons/file_icons/code.svg'
		'julia': 'icons/file_icons/julia.svg'
		'kdl': 'icons/file_icons/kdl.svg'
		'kotlin': 'icons/file_icons/kotlin.svg'
		'lock': 'icons/file_icons/lock.svg'
		'log': 'icons/file_icons/info.svg'
		'lua': 'icons/file_icons/lua.svg'
		'luau': 'icons/file_icons/luau.svg'
		'markdown': 'icons/file_icons/book.svg'
		'metal': 'icons/file_icons/metal.svg'
		'nim': 'icons/file_icons/nim.svg'
		'nix': 'icons/file_icons/nix.svg'
		'ocaml': 'icons/file_icons/ocaml.svg'
		'odin': 'icons/file_icons/odin.svg'
		'phoenix': 'icons/file_icons/phoenix.svg'
		'php': 'icons/file_icons/php.svg'
		'prettier': 'icons/file_icons/prettier.svg'
		'prisma': 'icons/file_icons/prisma.svg'
		'puppet': 'icons/file_icons/puppet.svg'
		'python': 'icons/file_icons/python.svg'
		'r': 'icons/file_icons/r.svg'
		'react': 'icons/file_icons/react.svg'
		'roc': 'icons/file_icons/roc.svg'
		'ruby': 'icons/file_icons/ruby.svg'
		'rust': 'icons/file_icons/rust.svg'
		'sass': 'icons/file_icons/sass.svg'
		'scala': 'icons/file_icons/scala.svg'
		'settings': 'icons/file_icons/settings.svg'
		'solidity': 'icons/file_icons/file.svg'
		'storage': 'icons/file_icons/database.svg'
		'stylelint': 'icons/file_icons/javascript.svg'
		'surrealql': 'icons/file_icons/surrealql.svg'
		'svelte': 'icons/file_icons/html.svg'
		'swift': 'icons/file_icons/swift.svg'
		'tcl': 'icons/file_icons/tcl.svg'
		'template': 'icons/file_icons/html.svg'
		'terminal': 'icons/file_icons/terminal.svg'
		'terraform': 'icons/file_icons/terraform.svg'
		'toml': 'icons/file_icons/toml.svg'
		'typescript': 'icons/file_icons/typescript.svg'
		'v': 'icons/file_icons/v.svg'
		'vbproj': 'icons/file_icons/file.svg'
		'vcs': 'icons/file_icons/git.svg'
		'video': 'icons/file_icons/video.svg'
		'vs_sln': 'icons/file_icons/file.svg'
		'vs_suo': 'icons/file_icons/file.svg'
		'vue': 'icons/file_icons/vue.svg'
		'vyper': 'icons/file_icons/vyper.svg'
		'wgsl': 'icons/file_icons/wgsl.svg'
		'yaml': 'icons/file_icons/yaml.svg'
		'zig': 'icons/file_icons/zig.svg'
	}
}
