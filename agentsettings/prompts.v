module agentsettings

pub const compaction_prompt = $embed_file('prompts/compaction_prompt.txt').to_string()
pub const summarize_thread_prompt = $embed_file('prompts/summarize_thread_prompt.txt').to_string()
pub const summarize_thread_detailed_prompt = $embed_file('prompts/summarize_thread_detailed_prompt.txt').to_string()
