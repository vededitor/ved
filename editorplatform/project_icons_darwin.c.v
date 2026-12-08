// SPDX-License-Identifier: GPL-3.0-or-later
module editorplatform

import icontheme
import v.embed_file

fn C.zp_draw_sidebar_icon(voidptr, &char, &u8, int, f64, f64, f64, f64, f64, f64) int

pub fn (mut window Window) draw_project_icon(name &string, folder bool, expanded bool, x f64, y f64, color Color) ! {
	path := if folder {
		if expanded { 'icons/file_icons/folder_open.svg'.to_owned() } else { 'icons/file_icons/folder.svg'.to_owned() }
	} else {
		icontheme.default_file_icon_path(name)
	}
	defer { drop_owned(path) }
	asset := project_icon_asset(&path)
	data := asset.data()
	if C.zp_draw_sidebar_icon(window.handle, path.str, data, asset.len, x, y, color.r, color.g, color.b, color.a) == 0 {
		return error(native_error(window.handle))
	}
}

fn project_icon_asset(path &string) embed_file.EmbedFileData {
	return match *path {
		'icons/file_icons/astro.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/astro.svg') }
		'icons/file_icons/audio.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/audio.svg') }
		'icons/file_icons/ballerina.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/ballerina.svg') }
		'icons/file_icons/book.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/book.svg') }
		'icons/file_icons/bun.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/bun.svg') }
		'icons/file_icons/c.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/c.svg') }
		'icons/file_icons/cairo.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/cairo.svg') }
		'icons/file_icons/code.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/code.svg') }
		'icons/file_icons/coffeescript.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/coffeescript.svg') }
		'icons/file_icons/cpp.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/cpp.svg') }
		'icons/file_icons/css.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/css.svg') }
		'icons/file_icons/dart.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/dart.svg') }
		'icons/file_icons/database.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/database.svg') }
		'icons/file_icons/diff.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/diff.svg') }
		'icons/file_icons/docker.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/docker.svg') }
		'icons/file_icons/editorconfig.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/editorconfig.svg') }
		'icons/file_icons/elixir.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/elixir.svg') }
		'icons/file_icons/elm.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/elm.svg') }
		'icons/file_icons/erlang.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/erlang.svg') }
		'icons/file_icons/eslint.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/eslint.svg') }
		'icons/file_icons/folder.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/folder.svg') }
		'icons/file_icons/folder_open.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/folder_open.svg') }
		'icons/file_icons/font.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/font.svg') }
		'icons/file_icons/fsharp.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/fsharp.svg') }
		'icons/file_icons/git.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/git.svg') }
		'icons/file_icons/gitlab.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/gitlab.svg') }
		'icons/file_icons/gleam.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/gleam.svg') }
		'icons/file_icons/go.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/go.svg') }
		'icons/file_icons/graphql.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/graphql.svg') }
		'icons/file_icons/haskell.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/haskell.svg') }
		'icons/file_icons/hcl.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/hcl.svg') }
		'icons/file_icons/helm.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/helm.svg') }
		'icons/file_icons/heroku.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/heroku.svg') }
		'icons/file_icons/html.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/html.svg') }
		'icons/file_icons/image.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/image.svg') }
		'icons/file_icons/info.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/info.svg') }
		'icons/file_icons/java.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/java.svg') }
		'icons/file_icons/javascript.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/javascript.svg') }
		'icons/file_icons/julia.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/julia.svg') }
		'icons/file_icons/jupyter.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/jupyter.svg') }
		'icons/file_icons/kdl.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/kdl.svg') }
		'icons/file_icons/kotlin.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/kotlin.svg') }
		'icons/file_icons/lock.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/lock.svg') }
		'icons/file_icons/lua.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/lua.svg') }
		'icons/file_icons/luau.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/luau.svg') }
		'icons/file_icons/metal.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/metal.svg') }
		'icons/file_icons/nim.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/nim.svg') }
		'icons/file_icons/nix.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/nix.svg') }
		'icons/file_icons/ocaml.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/ocaml.svg') }
		'icons/file_icons/odin.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/odin.svg') }
		'icons/file_icons/phoenix.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/phoenix.svg') }
		'icons/file_icons/php.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/php.svg') }
		'icons/file_icons/prettier.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/prettier.svg') }
		'icons/file_icons/prisma.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/prisma.svg') }
		'icons/file_icons/puppet.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/puppet.svg') }
		'icons/file_icons/python.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/python.svg') }
		'icons/file_icons/r.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/r.svg') }
		'icons/file_icons/react.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/react.svg') }
		'icons/file_icons/roc.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/roc.svg') }
		'icons/file_icons/ruby.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/ruby.svg') }
		'icons/file_icons/rust.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/rust.svg') }
		'icons/file_icons/sass.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/sass.svg') }
		'icons/file_icons/scala.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/scala.svg') }
		'icons/file_icons/settings.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/settings.svg') }
		'icons/file_icons/surrealql.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/surrealql.svg') }
		'icons/file_icons/swift.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/swift.svg') }
		'icons/file_icons/tcl.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/tcl.svg') }
		'icons/file_icons/terminal.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/terminal.svg') }
		'icons/file_icons/terraform.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/terraform.svg') }
		'icons/file_icons/toml.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/toml.svg') }
		'icons/file_icons/typescript.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/typescript.svg') }
		'icons/file_icons/v.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/v.svg') }
		'icons/file_icons/video.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/video.svg') }
		'icons/file_icons/vue.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/vue.svg') }
		'icons/file_icons/vyper.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/vyper.svg') }
		'icons/file_icons/wgsl.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/wgsl.svg') }
		'icons/file_icons/yaml.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/yaml.svg') }
		'icons/file_icons/zig.svg' { $embed_file('@VMODROOT/editorplatform/icons/file_icons/zig.svg') }
		else { $embed_file('@VMODROOT/editorplatform/icons/file_icons/file.svg') }
	}
}
