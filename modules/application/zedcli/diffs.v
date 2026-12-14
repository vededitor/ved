module zedcli

import sync.arc

pub fn diff_path_exists(host &arc.Arc[Runtime], path &string) bool {
	api := host.get()
	if api.api.exists(path) { return true }
	parsed := api.api.positioned_path(path)
	return api.api.exists(&parsed.path)
}

pub fn expand_directory_diff_pairs(host &arc.Arc[Runtime], pairs []FilePair) !DiffExpansion {
	mut result := DiffExpansion{}
	for pair in pairs {
		if host.get().api.is_dir(&pair.left) && host.get().api.is_dir(&pair.right) {
			mut expanded := expand_directory_pair(host, &pair.left, &pair.right)!
			defer { expanded.drop() }
			result.pairs << expanded.pairs.clone()
			for expanded.temps.len > 0 { result.temps << expanded.temps.pop() }
		} else {
			result.pairs << pair.clone()
		}
	}
	return result
}

pub fn expand_directory_pair(host &arc.Arc[Runtime], left &string, right &string) !DiffExpansion {
	left_files := collect_files(host, left)!
	right_files := collect_files(host, right)!
	mut relative := left_files.keys()
	for path in right_files.keys() { if path !in left_files { relative << path.clone() } }
	relative = sort_native_paths(host, relative)
	mut directories := [new_temp(host, .temp_dir, host.get().api.temp_dir()!)]
	defer { directories = []TempResource{} }
	mut result := DiffExpansion{}
	mut used := false
	for path in relative {
		if path in left_files && path in right_files {
			result.pairs << FilePair{left_files[path].clone(), right_files[path].clone()}
		} else if path in left_files {
			stub := create_empty_stub(host, mut directories[0], &path)!
			used = true
			result.pairs << FilePair{left_files[path].clone(), stub}
		} else if path in right_files {
			stub := create_empty_stub(host, mut directories[0], &path)!
			used = true
			result.pairs << FilePair{stub, right_files[path].clone()}
		}
	}
	if used { result.temps << directories.pop() }
	return result
}

pub fn collect_files(host &arc.Arc[Runtime], root &string) !map[string]string {
	mut files := map[string]string{}
	for entry in host.get().api.walk(root)! {
		if entry.regular_file {
			relative := host.get().api.strip_prefix(&entry.path, root) or { return error('stripping directory prefix: ${err.msg()}') }
			files[relative] = entry.path.clone()
		}
	}
	return files
}

pub fn create_empty_stub(host &arc.Arc[Runtime], mut directory TempResource, relative &string) !string {
	path := host.get().api.join_path(&directory.path, relative)
	if parent := host.get().api.parent_path(&path) { host.get().api.create_dir_all(&parent)! }
	mut file := own_resource(host, .file, host.get().api.create_file(&path)!)
	file.drop()
	return path
}

pub fn parse_path_in_wsl(host &arc.Arc[Runtime], source &string, wsl &string) !string {
	mut parsed := host.get().api.positioned_path(source)
	parts := wsl.split_nth('@', 2)
	mut args := []string{}
	if parts.len == 2 {
		if parts[0].len == 0 { return error('user is empty in wsl argument') }
		args = ['--distribution'.to_owned(), parts[1].clone(), '--user'.to_owned(), parts[0].clone()]
	} else {
		args = ['--distribution'.to_owned(), wsl.clone()]
	}
	mut first := args.clone()
	first << ['--exec'.to_owned(), 'realpath'.to_owned(), '-s'.to_owned(), parsed.path.clone()]
	output := host.get().api.command_output(&Command{ program: 'wsl.exe', args: first })!
	result := if output.success {
		output.stdout.clone()
	} else {
		mut fallback := args.clone()
		fallback << ['--'.to_owned(), 'realpath'.to_owned(), '-s'.to_owned(), parsed.path.clone()]
		fallback_output := host.get().api.command_output(&Command{ program: 'wsl.exe', args: fallback })!
		fallback_output.stdout.clone()
	}
	parsed.path = result.trim_space()
	return parsed.display()
}

pub fn (path &PositionedPath) display() string {
	mut text := path.path.clone()
	if line := path.line { text += ':${line}' }
	if column := path.column { text += ':${column}' }
	return text
}

// PathBuf::Ord compares native components, not the complete path bytes. Sorting
// indices keeps owners in one array while the native comparator only borrows.
fn sort_native_paths(host &arc.Arc[Runtime], paths []string) []string {
	indices := []int{len: paths.len, init: index}
	order := sort_path_indices(host, &paths, indices)
	mut result := []string{cap: paths.len}
	for index in order { result << paths[index].clone() }
	return result
}

fn sort_path_indices(host &arc.Arc[Runtime], paths &[]string, indices []int) []int {
	if indices.len < 2 { return indices }
	middle := indices.len / 2
	left := sort_path_indices(host, paths, indices[..middle].clone())
	right := sort_path_indices(host, paths, indices[middle..].clone())
	mut merged := []int{cap: indices.len}
	mut l := 0
	mut r := 0
	for l < left.len && r < right.len {
		left_path := paths[left[l]].clone()
		right_path := paths[right[r]].clone()
		if host.get().api.compare_paths(&left_path, &right_path) <= 0 {
			merged << left[l]
			l++
		} else {
			merged << right[r]
			r++
		}
	}
	for l < left.len {
		merged << left[l]
		l++
	}
	for r < right.len {
		merged << right[r]
		r++
	}
	return merged
}
