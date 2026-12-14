#!/usr/bin/env python3
"""Emit the declarative service pages from the pinned page_data.rs source.

This is a deliberately narrow source emitter, not a Rust interpreter. It copies
all page/setting text, order, scope, JSON paths, metadata and link aliases into
readable V. Ordinary optional-struct field accesses become SettingField lenses.
The nontrivial Rust closures are named, handwritten V functions in the adjacent
*_behavior.v files. Unexpected source structures fail instead of being skipped.
Run with the upstream page_data.rs path and the destination repository root.
"""

from pathlib import Path
import argparse
import json
import re
import sys

sys.path.insert(0, str(Path(__file__).parent))
from source_inventory import inventory, mask_rust


FIRST, LAST = 7344, 9832
PAGES = {
    "terminal": (7344, 8222, "Terminal"),
    "version_control": (8223, 8998, "Version Control"),
    "collaboration": (8999, 9103, "Collaboration"),
    "ai": (9104, 9785, "AI"),
    "network": (9786, 9832, "Network"),
}
PATH_OVERRIDES = {
    "terminal.shell$": "terminal.project.shell",
    "terminal.shell": "terminal.project.shell",
    "terminal.shell.program": "terminal.project.shell",
    "terminal.shell.args": "terminal.project.shell",
    "terminal.shell.title_override": "terminal.project.shell",
    "terminal.working_directory$": "terminal.project.working_directory",
    "terminal.working_directory.always": "terminal.project.working_directory",
    "terminal.env": "terminal.project.env",
    "terminal.detect_venv": "terminal.project.detect_venv",
    "git.disable_git": "git.enabled.disable_git",
    "git.enable_status": "git.enabled.enable_status",
    "git.enable_diff": "git.enabled.enable_diff",
    "audio.experimental.output_audio_device": "audio.output_audio_device",
    "audio.experimental.input_audio_device": "audio.input_audio_device",
    "disable_ai": "project.disable_ai",
    "edit_prediction.display_mode": "project.all_languages.edit_predictions.mode",
}
FALLBACKS = {
    "terminal.font_size": "theme.buffer_font_size",
    "terminal.font_family": "theme.buffer_font_family",
    "terminal.font_fallbacks": "theme.buffer_font_fallbacks",
    "terminal.font_features": "theme.buffer_font_features",
}
CUSTOM_PICKERS = {
    "terminal.shell$": "terminal_pick_shell_discriminant",
    "terminal.shell": "terminal_pick_shell_program",
    "terminal.shell.program": "terminal_pick_shell_with_arguments_program",
    "terminal.shell.args": "terminal_pick_shell_arguments",
    "terminal.shell.title_override": "terminal_pick_shell_title",
    "terminal.working_directory$": "terminal_pick_working_directory_discriminant",
    "terminal.working_directory.always": "terminal_pick_always_directory",
    "terminal.scrollbar.show": "terminal_pick_show_scrollbar",
    "audio.experimental.output_audio_device": "collaboration_pick_audio_output",
    "audio.experimental.input_audio_device": "collaboration_pick_audio_input",
}
CUSTOM_WRITERS = {
    "terminal.shell$": "terminal_write_shell_discriminant",
    "terminal.shell": "terminal_write_shell_program",
    "terminal.shell.program": "terminal_write_shell_with_arguments_program",
    "terminal.shell.args": "terminal_write_shell_arguments",
    "terminal.shell.title_override": "terminal_write_shell_title",
    "terminal.working_directory$": "terminal_write_working_directory_discriminant",
    "terminal.working_directory.always": "terminal_write_always_directory",
    "agent.threads_sidebar.position": "ai_write_threads_sidebar_position",
    "agent.threads_sidebar.default_width": "ai_write_threads_sidebar_default_width",
    "agent.threads_sidebar.auto_open": "ai_write_threads_sidebar_auto_open",
}
DYNAMICS = {
    "Shell": ("terminal_shell_discriminant", [0, 1, 3]),
    "Working Directory": ("terminal_working_directory_discriminant", [0, 0, 0, 0, 1]),
    "Disable Git Integration": ("version_control_git_integration_discriminant", [0, 2]),
    "Auto Fetch": ("version_control_auto_fetch_discriminant", [0, 1]),
    "Enabled": ("version_control_inline_blame_discriminant", [0, 1]),
}
CONSTANT_PATHS = {
    "zed_actions::AGENT_SKILLS_SETTINGS_PATH": "agent.skills",
    "zed_actions::AGENT_SANDBOX_SETTINGS_PATH": "agent.sandbox_permissions",
}


def v_string(value):
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t") + "'"


def first_string(text, label):
    match = re.search(r"\b" + label + r'\s*:\s*(?:Some\(\s*)?("(?:\\.|[^"\\])*")', text)
    if not match:
        raise ValueError(f"missing literal {label}: {text[:180]}")
    return json.loads(match[1])


def files_value(text):
    match = re.search(r"\bfiles:\s*((?:USER|PROJECT|SERVER)(?:\s*\|\s*(?:USER|PROJECT|SERVER))*)", text)
    assert match, text[:180]
    return match[1].lower()


def extract_pairs(masked):
    stack, pairs = [], {}
    for offset, char in enumerate(masked):
        if char in "([{":
            stack.append((char, offset))
        elif char in ")]}":
            left, start = stack.pop()
            assert "([{\n".index(left) == ")] }".replace(" ", "").index(char)
            pairs[start] = offset
    assert not stack
    return pairs


def audit_setting(item):
    """Reject unseen callback logic before choosing a generic field lens."""
    body, path = item["body"], item["json_path"]
    pick = re.search(r"\bpick:\s*\|[^|]*\|\s*(.*?)\s*,\s*write:", body, re.S)
    write = re.search(r"\bwrite:\s*\|[^|]*\|\s*\{", body, re.S)
    assert pick and write, item["source_line"]
    item["rust_pick"] = pick[1]
    body_mask, _ = mask_rust(body)
    body_pairs = extract_pairs(body_mask)
    opening = write.end() - 1
    item["rust_write"] = body[opening:body_pairs[opening] + 1]
    if path not in CUSTOM_WRITERS:
        normalized = re.sub(r"\s+", "", item["rust_write"]).strip("{};")
        normalized = re.sub(r"^(?:settings_content|content)\.", "", normalized)
        normalized = normalized.replace(".get_or_insert_default()", "")
        assert normalized == item["storage_path"] + "=value", (path, normalized)
    if path not in CUSTOM_PICKERS and path not in FALLBACKS:
        normalized = re.sub(r"\s+", "", item["rust_pick"]).strip("{}")
        normalized = re.sub(r"^(?:settings_content|content)\.", "", normalized)
        normalized = normalized.replace(".as_ref()", "").replace("?", "")
        assert normalized == item["storage_path"], (path, normalized)
    if path in FALLBACKS:
        member, fallback = path.rsplit(".", 1)[1], FALLBACKS[path]
        normalized = re.sub(r"\s+", "", item["rust_pick"]).strip("{}")
        expected = f"settings_content.terminal.as_ref().and_then(|terminal|terminal.{member}.as_ref()).or(settings_content.{fallback}.as_ref())"
        assert normalized == expected, (path, normalized)
    item["pick_implementation"] = CUSTOM_PICKERS.get(path, "SettingField.pick fallback_paths" if path in FALLBACKS else "SettingField.pick path")
    item["write_implementation"] = CUSTOM_WRITERS.get(path, "SettingField.write path")
    item["unimplemented"] = ".unimplemented()" in body
    item["source_explicit_type"] = (m[1] if (m := re.search(r"SettingField::<([^>]+)>", body)) else None)
    item["metadata"] = None
    if "metadata: Some" in body:
        metadata = {"placeholder": first_string(body, "placeholder")}
        for name in ["should_do_titlecase", "display_confirm_button", "display_clear_button", "confirm_on_focus_out", "treat_missing_text_as_empty"]:
            if flag := re.search(r"\b" + name + r":\s*(true|false)", body):
                metadata[name] = flag[1] == "true"
        item["metadata"] = metadata


def emit(source, root):
    text = source.read_text()
    lines = text.splitlines(keepends=True)
    masked, _ = mask_rust(text)
    pairs = extract_pairs(masked)
    source_inventory = inventory(source)
    offsets, total = [], 0
    for line in lines:
        offsets.append(total)
        total += len(line)
    start, stop = offsets[FIRST - 1], offsets[LAST]
    records = []
    settings = {}
    for match in re.finditer(r"\bSettingItem\s*\{", masked[start:stop]):
        offset = start + match.start()
        brace = masked.index("{", offset)
        end = pairs[brace] + 1
        body = text[offset:end]
        line = text.count("\n", 0, offset) + 1
        path = first_string(body, "json_path")
        settings[offset] = {
            "offset": offset,
            "end": end,
            "source_line": line,
            "v_name": f"services_setting_{line}",
            "title": first_string(body, "title"),
            "description": first_string(body, "description"),
            "json_path": path,
            "storage_path": PATH_OVERRIDES.get(path, path),
            "body": body,
            "files": files_value(body),
        }
        audit_setting(settings[offset])

    def setting_source(item):
        path, body = item["json_path"], item["body"]
        result = [f"// page_data.rs:{item['source_line']}",
                  f"fn {item['v_name']}() SettingItem {{", "\treturn SettingItem{",
                  f"\t\tsource_line: {item['source_line']}",
                  f"\t\ttitle: {v_string(item['title'])}",
                  f"\t\tdescription: {v_string(item['description'])}",
                  "\t\tfield: SettingField{",
                  f"\t\t\tsource_line: {item['source_line']}",
                  f"\t\t\tjson_path: {v_string(path)}",
                  f"\t\t\tpath: {v_string(item['storage_path'])}"]
        if path in FALLBACKS:
            result.append(f"\t\t\tfallback_paths: [{v_string(FALLBACKS[path])}]")
        if path in CUSTOM_PICKERS:
            result.append(f"\t\t\tpick_fn: {CUSTOM_PICKERS[path]}")
        if path in CUSTOM_WRITERS:
            result.append(f"\t\t\twrite_fn: {CUSTOM_WRITERS[path]}")
        if item["source_explicit_type"]:
            result.append(f"\t\t\tvalue_type: {v_string(item['source_explicit_type'])}")
        if ".unimplemented()" in body:
            result.append("\t\t\tunimplemented: true")
        if path == "agent.enable_feedback":
            result.append("\t\t\torganization_override: ai_agent_feedback_organization_override")
        else:
            assert "organization_override: None" in body
        result.append("\t\t}")
        if "metadata: Some" in body:
            result.append("\t\tmetadata: SettingsFieldMetadata{")
            result.append(f"\t\t\tplaceholder: {v_string(first_string(body, 'placeholder'))}")
            for name in ["should_do_titlecase", "display_confirm_button", "display_clear_button", "confirm_on_focus_out", "treat_missing_text_as_empty"]:
                if metadata := re.search(r"\b" + name + r":\s*(true|false)", body):
                    result.append(f"\t\t\t{name}: {metadata[1]}")
            result.append("\t\t}")
        else:
            assert "metadata: None" in body
        result.extend([f"\t\tfiles: {item['files']}", "\t}", "}"])
        return "\n".join(result)

    def item_at(offset, kind):
        opening = masked.index("(", offset)
        end = pairs[opening] + 1
        body = text[opening:end]
        line = text.count("\n", 0, offset) + 1
        if kind == "SectionHeader":
            return f"section({v_string(json.loads(re.search(r'\(\s*(\"(?:\\.|[^\"\\])*\")', body)[1]))})"
        if kind == "SettingItem":
            start_item = next(k for k in settings if opening < k < end)
            return f"setting({settings[start_item]['v_name']}())"
        if kind == "DynamicItem":
            children = [item for key, item in settings.items() if opening < key < end]
            discrim = children[0]
            picker, counts = DYNAMICS[discrim["title"]]
            assert sum(counts) == len(children) - 1
            arrays, index = [], 1
            for count in counts:
                arrays.append("[" + ", ".join(c["v_name"] + "()" for c in children[index:index + count]) + "]" if count else "[]SettingItem{}")
                index += count
            return "\n".join(["dynamic(DynamicItem{", f"\t\tsource_line: {line}", f"\t\tdiscriminant: {discrim['v_name']}()", f"\t\tpick_discriminant: {picker}", "\t\tfields: [", *[f"\t\t\t{array}," for array in arrays], "\t\t]", "\t})"])
        if kind == "SubPageLink":
            path_literal = re.search(r'json_path:\s*Some\(\s*("(?:\\.|[^"\\])*"|[a-zA-Z_][a-zA-Z_0-9:]*)\s*\)', body)[1]
            path = json.loads(path_literal) if path_literal.startswith('"') else CONSTANT_PATHS[path_literal]
            aliases = re.search(r"search_aliases:\s*&\[(.*?)\]", body, re.S)[1]
            alias_list = [json.loads(value) for value in re.findall(r'"(?:\\.|[^"\\])*"', aliases)]
            renderer = re.search(r"render:\s*(\w+)", body)[1]
            in_json = re.search(r"in_json:\s*(true|false)", body)[1]
            return "\n".join(["subpage(SubPageLink{", f"\t\tsource_line: {line}", f"\t\ttitle: {v_string(first_string(body, 'title'))}", "\t\tpage_type: .other", f"\t\tdescription: {v_string(first_string(body, 'description'))}", f"\t\tjson_path: {v_string(path)}", f"\t\tsearch_aliases: [{', '.join(map(v_string, alias_list))}]" if alias_list else "\t\tsearch_aliases: []string{}", f"\t\tin_json: {in_json}", f"\t\tfiles: {files_value(body)}", f"\t\trenderer: {v_string(renderer)}", "\t})"])
        if kind == "ActionLink":
            assert "open_audio_test_window(window, cx);" in body
            return "\n".join(["action(ActionLink{", f"\t\tsource_line: {line}", f"\t\ttitle: {v_string(first_string(body, 'title'))}", f"\t\tdescription: {v_string(first_string(body, 'description'))}", f"\t\tbutton_text: {v_string(first_string(body, 'button_text'))}", f"\t\tfiles: {files_value(body)}", "\t\thandler: collaboration_test_audio", "\t})"])
        raise ValueError(kind)

    root.joinpath('modules/settings/settingspage').mkdir(exist_ok=True)
    for page_name, (first, last, title) in PAGES.items():
        functions = [item for item in source_inventory["functions"] if first <= item["source_line"] <= last]
        page_function, sections = functions[0], functions[1:]
        output = ["// SPDX-License-Identifier: GPL-3.0-or-later", "module settingspage", "", "// Generated declarative data; see scripts/emit_settings_services.py.", "// Nontrivial field callbacks are translated explicitly in the *_behavior.v files.", ""]
        for section in sections:
            v_name = page_name + "_" + section["rust_name"]
            begin = offsets[section["source_line"] - 1]
            end = offsets[section["end_line"]]
            matched = list(re.finditer(r"SettingsPageItem::(SectionHeader|SettingItem|DynamicItem|SubPageLink|ActionLink)\s*\(", masked[begin:end]))
            assert matched, section
            output.extend([f"// page_data.rs:{section['source_line']} — {section['rust_name']}", f"fn {v_name}(_ &PageContext) []SettingsPageItem {{", "\treturn ["])
            for match in matched:
                expression = item_at(begin + match.start(), match[1])
                output.extend("\t\t" + line for line in expression.splitlines())
                output[-1] += ","
            output.extend(["\t]", "}", ""])
            records.append({"rust_name": section["rust_name"], "source_line": section["source_line"], "end_line": section["end_line"], "v_file": f"settingspage/{page_name}.v", "v_symbol": v_name, "implementation": "ordered page descriptors, generic field lenses and named V callbacks"})
        # Preserve concat_sections! order rather than assuming declaration order.
        page_source = "".join(lines[first - 1:last])
        concat = re.search(r"items:\s*concat_sections!\s*([\[(])", page_source, re.S)
        assert concat, page_name
        opening = offsets[first - 1] + concat.end() - 1
        calls = re.findall(r"(\w+)\([^)]*\)", text[opening + 1:pairs[opening]])
        output.extend([f"// page_data.rs:{first} — {page_name}_page", f"pub fn {page_name}_page(cx &PageContext) SettingsPage {{", "\tmut items := []SettingsPageItem{}"])
        for call in calls:
            symbol = page_name + "_" + call if any(s["rust_name"] == call for s in sections) else call
            assert symbol != call or call == "edit_prediction_language_settings_section"
            output.append(f"\titems << {symbol}(cx)")
        output.extend(["\treturn SettingsPage{", f"\t\ttitle: {v_string(title)}", "\t\titems: items", "\t}", "}", ""])
        records.append({"rust_name": page_function["rust_name"], "source_line": first, "end_line": last, "v_file": f"settingspage/{page_name}.v", "v_symbol": f"{page_name}_page", "implementation": "source-ordered section concatenation"})
        for item in settings.values():
            if first <= item["source_line"] <= last:
                output.extend([setting_source(item), ""])
        root.joinpath(f"modules/settings/settingspage/{page_name}.v").write_text("\n".join(output))

    comments = [c for c in source_inventory["comments"] if FIRST <= c["line"] <= LAST]
    comment_output = ["// SPDX-License-Identifier: GPL-3.0-or-later", "module settingspage", "", "// Verbatim source comments for the service-page translation.", "// Comment text is retained independently of generated descriptor formatting.", ""]
    for comment in comments:
        comment_output.extend([f"// page_data.rs:{comment['line']}", *["// " + line for line in comment["text"].splitlines()], ""])
    root.joinpath('modules/settings/settingspage/services_comments.v').write_text("\n".join(comment_output))
    manifest = {
        "source": "crates/settings_ui/src/page_data.rs",
        "source_commit": "1ee5d079e0c70319134f3579db345be210b808bb",
        "source_first_line": FIRST,
        "source_last_line": LAST,
        "functions": sorted(records, key=lambda item: item["source_line"]),
        "settings": [{key: value for key, value in item.items() if key not in ["offset", "end", "body", "rust_pick", "rust_write"]} for item in settings.values()],
        "comments": comments,
        "external_adapters": ["open_audio_test_window", "render_llm_providers_page", "render_external_agents_page", "render_mcp_servers_page", "render_skills_setup_page", "render_sandbox_settings_page", "render_tool_permissions_setup_page"],
        "source_local_dependencies": ["show_scrollbar_or_editor", "edit_prediction_language_settings_section"],
        "value_representation": "Rust-exact enum tags; tuple payload at fields.value; Audio{Input,Output}DeviceName wraps variant Some/None at fields.value",
    }
    root.joinpath('translations/mappings/settings/page_data_services_map.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    callbacks = []
    for match in re.finditer(r"\|(?:[A-Za-z_][A-Za-z0-9_, \t]*|)\|", masked[start:stop]):
        offset = start + match.start()
        prefix = masked[max(start, offset - 120):offset].rstrip()
        owner = next((item for item in settings.values() if item["offset"] <= offset < item["end"]), None)
        implementation, role = None, None
        if prefix.endswith("pick:"):
            role, implementation = "field_pick", owner["pick_implementation"]
        elif prefix.endswith("write:"):
            role, implementation = "field_write", owner["write_implementation"]
        elif prefix.endswith("pick_discriminant:"):
            dynamic_match = list(re.finditer(r"SettingsPageItem::DynamicItem\(", masked[start:offset]))[-1]
            dynamic_start = start + dynamic_match.start()
            discriminant = next(item for key, item in settings.items() if dynamic_start < key < offset)
            role, implementation = "dynamic_discriminant", DYNAMICS[discriminant["title"]][0]
        elif prefix.endswith(".get_or_insert_with("):
            role, implementation = "enum_default", owner["write_implementation"]
        elif prefix.endswith(".filter("):
            role, implementation = "nonempty_title_filter", "terminal_write_shell_title"
        elif prefix.endswith(".and_then("):
            role, implementation = "terminal_font_optional_field", owner["pick_implementation"]
        elif prefix.endswith(".map("):
            dynamic_match = list(re.finditer(r"SettingsPageItem::DynamicItem\(", masked[start:offset]))[-1]
            dynamic_start = start + dynamic_match.start()
            discriminant = next(item for key, item in settings.items() if dynamic_start < key < offset)
            role, implementation = "enum_variant_fields", "terminal_environment_section DynamicItem.fields for " + discriminant["title"]
        elif prefix.endswith("show_scrollbar_or_editor(settings_content,"):
            role, implementation = "terminal_scrollbar_direct_pick", "terminal_pick_direct_scrollbar"
        elif prefix.endswith("Arc::new("):
            role, implementation = "audio_action", "collaboration_test_audio"
        elif prefix.endswith("organization_override: Some("):
            role, implementation = "organization_override", "ai_agent_feedback_organization_override"
        else:
            raise ValueError(f"Unmapped closure at {text.count(chr(10), 0, offset) + 1}: {prefix[-80:]}")
        callbacks.append({"source_line": text.count("\n", 0, offset) + 1, "source_signature": text[offset:start + match.end()], "role": role, "v_implementation": implementation, "setting_json_path": owner["json_path"] if owner else None})
    root.joinpath('translations/reports/page_data_services_fields.json').write_text(json.dumps({
        "source": manifest["source"],
        "source_commit": manifest["source_commit"],
        "source_first_line": FIRST,
        "source_last_line": LAST,
        "field_count": len(settings),
        "closure_count": len(callbacks),
        "fields": [{key: value for key, value in item.items() if key not in ["offset", "end", "body"]} for item in settings.values()],
        "closures": callbacks,
        "dynamic_variant_order": {"Shell": ["System", "Program", "WithArguments"], "WorkingDirectory": ["CurrentFileDirectory", "CurrentProjectDirectory", "FirstProjectDirectory", "AlwaysHome", "Always"]},
        "variant_order_source": "crates/settings_content/src/terminal.rs:268-318",
    }, indent=2, ensure_ascii=False) + "\n")
    print(f"Emitted {len(PAGES)} pages, {len(records)} named source functions, {len(settings)} settings, {len(comments)} comments.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("repository", type=Path)
    args = parser.parse_args()
    emit(args.source, args.repository)
