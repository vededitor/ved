// SPDX-License-Identifier: GPL-3.0-or-later
module pythonlang

// Probe baseline Python; Windows Store shims must not be mistaken for interpreters.
pub fn find_base_python(host &Host) !Text {
	for candidate in ['python3', 'python'] {
		found := which(host, candidate.clone())!
		if !found.present { continue }
		output := call(host, &Request{
			op:   .process
			path: found.value.clone()
			args: [
				'-c',
				'print(1 + 2)',
			]
		}) or { continue }
		if output.text.trim(' \t\n\r\v\f') != '3' { continue }
		return found.clone()
	}
	return Text{}
}

pub fn ensure_venv(host &Host) !string {
	python := find_base_python(host)!
	if !python.present {
		suffix := if host.platform == .windows {
			'. Install Python from the Microsoft Store, or manually from https://www.python.org/downloads/windows.'
		} else {
			''
		}
		return error('Could not find Python installation for PyLSP' + suffix)
	}
	workdir := call(host, &Request{ op: .download_dir, server: .pylsp, text: 'pylsp' })!
	if !workdir.present { return error('Could not get working directory for PyLSP') }
	path := path_join(host, workdir.text.clone(), 'pylsp-venv')!
	if !path_exists(host, path.clone(), false, false)! {
		// The source awaits output but does not inspect the exit status here.
		call(host, &Request{
			op:         .process
			path:       python.value.clone()
			other_path: workdir.text.clone()
			args:       [
				'-m',
				'venv',
				'pylsp-venv',
			]
		})!
	}
	return path
}

pub fn (mut adapter Adapter) base_venv() !string {
	if !adapter.venv_initialized {
		result := ensure_venv(&adapter.host) or {
			adapter.venv_initialized = true
			adapter.venv_error = err.msg()
			return error(adapter.venv_error.clone())
		}
		adapter.venv_initialized = true
		adapter.venv_path = result.clone()
	}
	if adapter.venv_error.len > 0 { return error(adapter.venv_error.clone()) }
	return adapter.venv_path.clone()
}

fn fetch_pylsp_binary(host &Host) !Binary {
	venv := ensure_venv(host)!
	directory := path_join(host, venv.clone(), binary_dir(host))!
	pip := path_join(host, directory.clone(), 'pip3')!
	for package in ['python-lsp-server[all]', 'pylsp-mypy'] {
		output := call(host, &Request{
			op:   .process
			path: pip.clone()
			args: [
				'install',
				package.clone(),
				'--upgrade',
			]
		})!
		if !output.success { return error(package + ' installation failed') }
	}
	pylsp := path_join(host, directory.clone(), 'pylsp')!
	found := which(host, pylsp.clone())!
	if !found.present { return error('pylsp installation was incomplete') }
	return Binary{ present: true, path: pylsp.clone() }
}
