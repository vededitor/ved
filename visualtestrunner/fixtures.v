// SPDX-License-Identifier: GPL-3.0-or-later
module visualtestrunner

import os
import rand

pub const main_rs = 'fn main() {\n    println!("Hello, world!");\n\n    let x = 42;\n    let y = x * 2;\n\n    if y > 50 {\n        println!("y is greater than 50");\n    } else {\n        println!("y is not greater than 50");\n    }\n\n    for i in 0..10 {\n        println!("i = {}", i);\n    }\n}\n\nfn helper_function(a: i32, b: i32) -> i32 {\n    a + b\n}\n\nstruct MyStruct {\n    field1: String,\n    field2: i32,\n}\n\nimpl MyStruct {\n    fn new(name: &str, value: i32) -> Self {\n        Self {\n            field1: name.to_string(),\n            field2: value,\n        }\n    }\n\n    fn get_value(&self) -> i32 {\n        self.field2\n    }\n}\n'
pub const lib_rs = '//! A sample library for visual testing\n\npub mod utils;\n\n/// A public function in the library\npub fn library_function() -> String {\n    "Hello from lib".to_string()\n}\n\n#[cfg(test)]\nmod tests {\n    use super::*;\n\n    #[test]\n    fn it_works() {\n        assert_eq!(library_function(), "Hello from lib");\n    }\n}\n'
pub const utils_rs = "//! Utility functions\n\n/// Format a number with commas\npub fn format_number(n: u64) -> String {\n    let s = n.to_string();\n    let mut result = String::new();\n    for (i, c) in s.chars().rev().enumerate() {\n        if i > 0 && i % 3 == 0 {\n            result.push(',');\n        }\n        result.push(c);\n    }\n    result.chars().rev().collect()\n}\n\n/// Calculate fibonacci number\npub fn fibonacci(n: u32) -> u64 {\n    match n {\n        0 => 0,\n        1 => 1,\n        _ => fibonacci(n - 1) + fibonacci(n - 2),\n    }\n}\n"
pub const cargo_toml = '[package]\nname = "test_project"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\n'
pub const readme = '# Test Project\n\nThis is a test project for visual testing of Zed.\n\n## Features\n\n- Feature 1\n- Feature 2\n- Feature 3\n\n## Usage\n\n```bash\ncargo run\n```\n'
pub const test_content = 'fn main() {\n    println!("Hello");\n    let x = 42;\n}\n'
pub const modified_content = "import { ScrollArea } from 'components';\nimport { ButtonAlt, Tooltip } from 'ui';\nimport { Message, FileEdit } from 'types';\nimport { AiPaneTabContext } from 'context';\n"

// The Rust fixture files remain Rust: these are screenshot input data, not
// executable parts of the V port. Every byte is preserved from the source.
// BEGIN ADAPTED SOURCE COMMENTS create_test_files
// Source L839: Create src directory
// Source L843: Create main.rs
// Source L885: Create lib.rs
// Source L907: Create utils.rs
// Source L934: Create Cargo.toml
// Source L945: Create README.md
// END ADAPTED SOURCE COMMENTS
pub fn create_test_files(project_path &string) ! {
	src_dir := os.join_path(*project_path, 'src')
	os.mkdir_all(src_dir)!
	os.write_file(os.join_path(src_dir, 'main.rs'), main_rs)!
	os.write_file(os.join_path(src_dir, 'lib.rs'), lib_rs)!
	os.write_file(os.join_path(src_dir, 'utils.rs'), utils_rs)!
	os.write_file(os.join_path(*project_path, 'Cargo.toml'), cargo_toml)!
	os.write_file(os.join_path(*project_path, 'README.md'), readme)!
}

// Intentionally keep temporary directories. Worktree background tasks can
// outlive a scenario, so early automatic deletion would race the scanner.
fn temporary_directory() !string {
	directory := os.join_path(os.temp_dir(), 'zed_visual_' + rand.uuid_v4())
	os.mkdir(directory, mode: 0o700)!
	return os.real_path(directory)
}

fn temporary_project() !string {
	directory := temporary_directory()!
	project := os.join_path(directory, 'project')
	os.mkdir_all(project)!
	return project
}
