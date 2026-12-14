// SPDX-License-Identifier: GPL-3.0-or-later
module typescriptlang

import os

pub fn (data &PackageData) fill_task_templates(mut tasks []TaskTemplate) {
	for framework in ['jest', 'vitest', 'mocha', 'jasmine', 'bun', 'node'] {
		if framework !in data.paths { continue }
		cwd := Text{ present: true, value: '$ZED_CUSTOM_TYPESCRIPT_${framework.to_upper()}_PACKAGE_PATH' }
		runner := if framework in ['bun', 'node'] {
			framework.clone()
		} else {
			'$ZED_CUSTOM_TYPESCRIPT_RUNNER'
		}
		mut base := []string{}
		match framework {
			'bun' { base = ['test'] }
			'node' { base = ['--test'] }
			else {
				base = ['exec', '--', framework.clone()]
				if framework == 'jest' { base << '--runInBand' }
				if framework == 'vitest' {
					base << 'run'
					base << '--no-file-parallelism'
				}
			}
		}
		mut file_args := base.clone()
		file_args << '$ZED_FILE'
		file_label := if framework in ['bun', 'node'] {
			'${framework} test file test'
		} else {
			'${framework} file test'
		}
		tasks << TaskTemplate{
			label:   file_label
			command: runner.clone()
			args:    file_args
			cwd:     cwd.clone()
			tags:    if framework == 'node' {
				['ts-test', 'js-test', 'tsx-test']
			} else {
				[]string{}
			}
		}
		mut test_args := base.clone()
		match framework {
			'jest', 'vitest' {
				test_args << '--testNamePattern'
				test_args << '"$ZED_CUSTOM_TYPESCRIPT_${framework.to_upper()}_TEST_NAME"'
			}
			'bun' {
				test_args << '--test-name-pattern'
				test_args << '"$ZED_CUSTOM_TYPESCRIPT_BUN_TEST_NAME"'
			}
			'node' {
				test_args << '--test-name-pattern'
				test_args << '"$ZED_SYMBOL"'
			}
			'mocha' {
				test_args << '--grep'
				test_args << '"$ZED_SYMBOL"'
			}
			'jasmine' { test_args << '--filter=$ZED_SYMBOL' }
			else {}
		}
		test_args << '$ZED_FILE'
		tasks << TaskTemplate{
			label:   '${framework} test $ZED_SYMBOL'
			command: runner.clone()
			args:    test_args
			cwd:     cwd.clone()
			tags:    [
				'ts-test',
				'js-test',
				'tsx-test',
			]
		}
	}
	mut counts := map[string]int{}
	for script in data.scripts { counts[script.name]++ }
	for script in data.scripts {
		directory := os.dir(script.path)
		parent := os.file_name(directory.clone())
		label := if counts[script.name] > 1 && parent != '' && parent != '/' {
			'${parent}/package.json > ${script.name}'
		} else {
			'package.json > ${script.name}'
		}
		tasks << TaskTemplate{
			label:   label
			command: '$ZED_CUSTOM_TYPESCRIPT_RUNNER'
			args:    [
				'run',
				script.name.clone(),
			]
			tags:    ['package-script']
			cwd:     Text{ present: true, value: directory.clone() }
		}
	}
}
