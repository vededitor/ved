// SPDX-License-Identifier: GPL-3.0-or-later
module installclibinary

pub const cant_install_docs_url='https://zed.dev/docs/macos#cant-install-cli'
pub const link_path='/usr/local/bin/zed'
pub const linux_prompt_detail='If you installed Zed from our official release add ~/.local/bin to your PATH.\n\nIf you installed Zed from a different source like your package manager, then you may need to create an alias/symlink manually.\n\nDepending on your package manager, the CLI might be named zeditor, zedit, zed-editor or something else.'
pub enum InstallStatus {installed cancelled}
pub struct InstallResult {pub: status InstallStatus; path string}
// Platform installation is a typed host service. Its privileged method
// must obtain native administrator consent, never interpolate shell input,
// and operate only on the validated application CLI and fixed destination.
pub interface Host {
mut:
 auxiliary_executable(&string) !string
 read_link(&string) ?string
 remove_old_cli_link(&string) !
 create_symlink(&string,&string) !
 install_with_native_admin_consent(&string,&string) !InstallResult
 warning_prompt(string,string)
 show_failure_notification(string,string,string,string)
 show_toast(string)
 release_display_name() string
 register_zed_scheme() !
 log_error(string)
}
pub fn install_script(mut host Host) !InstallResult {
 cli:=host.auxiliary_executable(&'cli')!
 // Don't recreate a symlink already pointing to the same binary.
 if old:=host.read_link(&link_path){
  if old==cli{return InstallResult{path:link_path}}
 }
 // Try normal permissions first; do not remove unrelated regular files.
 host.remove_old_cli_link(&link_path) or {host.log_error(err.msg())}
 host.create_symlink(&cli,&link_path) or {
  // Native prompt cancellation is not an installation failure.
  return host.install_with_native_admin_consent(&cli,&link_path)
 }
 return InstallResult{path:link_path}
}
pub fn install_cli_binary(mut host Host) {
 $if linux || freebsd {
  host.warning_prompt('CLI should already be installed',linux_prompt_detail)
 }$else{
  result:=install_script(mut host) or {
   host.log_error('failed to install zed CLI: ${err.msg()}')
   host.show_failure_notification("Couldn't install the Zed CLI",'You can add `zed` to your PATH manually.','Show me how',cant_install_docs_url)
   return
  }
  if result.status==.cancelled{return}
  host.show_toast('Installed `zed` to ${result.path}. You can launch ${host.release_display_name()} from your terminal.')
  host.register_zed_scheme() or {host.log_error(err.msg())}
 }
}
