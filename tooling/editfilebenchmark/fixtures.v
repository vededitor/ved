module editfilebenchmark

pub fn fixtures(generators &Generators) ![]EditFixture {
	return [
		make_fixture('tiny_function_rewrite',2,EditPattern{kind:.localized_rewrite,start_line:12,line_count:6},seed,generators)!,
		make_fixture('small_function_rewrite',5,EditPattern{kind:.localized_rewrite,start_line:22,line_count:12},seed+1,generators)!,
		make_fixture('medium_many_small_changes',8,EditPattern{kind:.many_small_changes,every_nth_line:7},seed+2,generators)!,
		make_fixture('medium_insertions',8,EditPattern{kind:.insert_helper_blocks,every_nth_line:9},seed+3,generators)!,
		make_large_multi_edit_fixture('large_multi_edit',80,16,seed+4,generators)!,
	]
}
fn rust_file_line_count(function_count int) int { return rust_module_header_lines+function_count*rust_function_lines+5 }

pub fn make_fixture(name string,function_count int,pattern EditPattern,random_seed u64,generators &Generators) !EditFixture {
	mut rng:=generators.seed_rng(random_seed)!
	old_lines:=generators.random_rust_file(mut rng,rust_file_line_count(function_count))!
	range:=edit_range(&old_lines,&pattern)
	old_text:=old_lines[range.start..range.end].join('\n')
	mut new_lines:=old_lines.clone()
	match pattern.kind {
		.localized_rewrite {
			mut block:=new_lines[range.start..range.end].clone()
			rewrite_local_block(mut block,mut rng,generators)!
			for index in 0..block.len { new_lines[range.start+index]=block[index].clone() }
		}
		.many_small_changes {
			mut block:=new_lines[range.start..range.end].clone()
			rewrite_many_small_lines(mut block,pattern.every_nth_line,mut rng,generators)!
			for index in 0..block.len { new_lines[range.start+index]=block[index].clone() }
		}
		.insert_helper_blocks { insert_helper_blocks(mut new_lines,range,pattern.every_nth_line,mut rng,generators)! }
	}
	end:=range.end+int_max(0,new_lines.len-old_lines.len)
	return EditFixture{name:name,old_file_text:old_lines.join('\n'),expected_file_text:new_lines.clone().join('\n'),edits:[EditOp{old_text:old_text,new_text:new_lines[range.start..end].join('\n')}]}
}

struct Replacement implements Owned {
	function_index int
	lines []string
}
pub fn make_large_multi_edit_fixture(name string,function_count int,edit_count int,random_seed u64,generators &Generators) !EditFixture {
	assert function_count>0 && edit_count>0
	mut rng:=generators.seed_rng(random_seed)!
	old_lines:=generators.random_rust_file(mut rng,rust_file_line_count(function_count))!
	old_text:=old_lines.join('\n')
	step:=int_max(function_count/edit_count,1)
	mut picks:=[]int{}
	for k in 0..edit_count { value:=int_min(k*step,function_count-1);if picks.len==0 || picks.last()!=value {picks<<value} }
	mut replacements:=[]Replacement{}
	for index in picks { replacements<<Replacement{function_index:index,lines:large_function_lines(mut rng,index,generators)!} }
	mut edits:=[]EditOp{}
	for replacement in replacements {
		start:=rust_module_header_lines+replacement.function_index*rust_function_lines
		end:=start+rust_function_body_lines
		edits<<EditOp{old_text:old_lines[start..end].join('\n'),new_text:replacement.lines.join('\n')}
	}
	mut new_lines:=old_lines.clone()
	for index:=replacements.len-1;index>=0;index-- {
		replacement_lines:=replacements[index].lines.clone()
		function_index:=replacements[index].function_index
		start:=rust_module_header_lines+function_index*rust_function_lines
		end:=start+rust_function_body_lines
		mut joined:=new_lines[..start].clone()
		joined<<replacement_lines.clone()
		joined<<new_lines[end..].clone()
		new_lines=joined.clone()
	}
	return EditFixture{name:name,old_file_text:old_text,expected_file_text:new_lines.join('\n'),edits:edits}
}

pub fn large_function_lines(mut rng RandomSource,index int,generators &Generators) ![]string {
	function_name:=generators.identifier(mut rng,index+40_000)!
	argument_name:=generators.identifier(mut rng,index+41_000)!
	mut lines:=['    pub fn ${function_name}(&mut self, ${argument_name}: usize) -> Result<usize> {','        let mut accumulator = ${argument_name};']
	body_lines:=generators.range(mut rng,30,42)!
	for body_index in 0..body_lines {
		local:=generators.identifier(mut rng,index+50_000+body_index)!
		multiplier:=generators.range(mut rng,2,19)!
		offset:=generators.range(mut rng,1,256)!
		match body_index%4 {
			0 { lines<<'        let ${local} = accumulator.saturating_mul(${multiplier}).saturating_add(${offset});' }
			1 { lines<<'        accumulator = ${local}.saturating_sub(self.version % ${offset}.max(1));' }
			2 { lines<<'        if ${local} % ${multiplier} == 0 { accumulator = accumulator.saturating_add(${local}); }' }
			else { lines<<'        self.buffers.insert("${local}".to_string(), accumulator);' }
		}
	}
	lines<<'        self.version = self.version.saturating_add(accumulator);'
	lines<<'        Ok(accumulator)'
	lines<<'    }'
	return lines
}

pub fn edit_range(lines &[]string,pattern &EditPattern) LineRange {
	mut range:=if pattern.kind==.localized_rewrite { LineRange{start:pattern.start_line,end:int_min(pattern.start_line+pattern.line_count,lines.len)} } else { LineRange{start:10,end:int_max(0,lines.len-5)} }
	for range.end>range.start && lines[range.end-1].len==0 { range.end-- }
	return range
}

pub fn rewrite_local_block(mut lines []string,mut rng RandomSource,generators &Generators) ! {
	for index in 0..lines.len {
		line:=lines[index].clone()
		suffix:=generators.identifier(mut rng,index+10_000)!
		if line.contains('saturating_add') { lines[index]='        let ${suffix} = self.version.checked_add(${index}).context("version overflow")?;'
		} else if line.contains('saturating_sub') { amount:=generators.range(mut rng,8,256)!;lines[index]='            ${suffix}.saturating_sub(${amount});'
		} else if line.trim_space().len==0 { lines[index]='        tracing::trace!(target: "agent_bench", value = ${index});'
		} else { lines[index]='${line} // updated ${suffix}' }
	}
}

pub fn rewrite_many_small_lines(mut lines []string,every_nth_line int,mut rng RandomSource,generators &Generators) ! {
	assert every_nth_line>0
	for index in 0..lines.len {
		if index%every_nth_line==0 || lines[index].trim_space().len==0 { continue }
		suffix:=generators.identifier(mut rng,index+20_000)!
		lines[index]='${lines[index]} // audited ${suffix}'
	}
}

pub fn insert_helper_blocks(mut lines []string,range LineRange,every_nth_line int,mut rng RandomSource,generators &Generators) ! {
	assert every_nth_line>0
	mut index:=range.start
	for index<int_min(range.end,lines.len) {
		if index%every_nth_line==0 && lines[index].trim_space().len>0 {
			suffix:=generators.identifier(mut rng,index+30_000)!
			lines.insert(index,['        let ${suffix}_before = self.version;','        tracing::debug!(version = ${suffix}_before);'])
			index+=2
		}
		index++
	}
}
