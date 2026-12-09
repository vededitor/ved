module xtaskwebexamples

import strings

const example_template = '<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>GPUI Web: {name}</title>
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        html, body {
            width: 100%; height: 100%; overflow: hidden;
            background: #1e1e2e; color: #cdd6f4;
            font-family: system-ui, -apple-system, sans-serif;
        }
        canvas { display: block; width: 100%; height: 100%; }
        #loading {
            position: fixed; inset: 0;
            display: flex; align-items: center; justify-content: center;
            font-size: 1.25rem; opacity: 0.6;
        }
        #loading.hidden { display: none; }
    </style>
</head>
<body>
    <div id="loading">Loading {name}…</div>
    <script type="module">
        import init from \'./{name}.js\';
        await init();
        document.getElementById(\'loading\').classList.add(\'hidden\');
    </script>
</body>
</html>
'

const gallery_template = '<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>GPUI Web Examples</title>
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        html, body {
            width: 100%; height: 100%; overflow: hidden;
            background: #1e1e2e; color: #cdd6f4;
            font-family: system-ui, -apple-system, sans-serif;
        }
        #app { display: flex; width: 100%; height: 100%; }

        #sidebar {
            width: 240px; min-width: 240px;
            background: #181825;
            border-right: 1px solid #313244;
            display: flex; flex-direction: column;
        }
        #sidebar-header {
            padding: 16px 14px 12px;
            font-size: 0.8rem; font-weight: 700;
            text-transform: uppercase; letter-spacing: 0.08em;
            color: #a6adc8; border-bottom: 1px solid #313244;
        }
        #sidebar-header span {
            font-size: 1rem; text-transform: none; letter-spacing: normal;
            color: #cdd6f4; display: block; margin-top: 2px;
        }
        #example-list {
            flex: 1; overflow-y: auto; padding: 8px 0;
        }
        .example-btn {
            display: block; width: 100%;
            padding: 8px 14px; border: none;
            background: transparent; color: #bac2de;
            font-size: 0.85rem; text-align: left;
            cursor: pointer;
            font-family: \'SF Mono\', \'Fira Code\', \'Cascadia Code\', monospace;
        }
        .example-btn:hover { background: #313244; color: #cdd6f4; }
        .example-btn.active { background: #45475a; color: #f5e0dc; font-weight: 600; }

        #main { flex: 1; display: flex; flex-direction: column; min-width: 0; }
        #toolbar {
            height: 40px; display: flex; align-items: center;
            padding: 0 16px; gap: 12px;
            background: #1e1e2e; border-bottom: 1px solid #313244;
            font-size: 0.8rem; color: #a6adc8;
        }
        #current-name {
            font-weight: 600; color: #cdd6f4;
            font-family: \'SF Mono\', \'Fira Code\', \'Cascadia Code\', monospace;
        }
        #open-tab {
            margin-left: auto; padding: 4px 10px;
            border: 1px solid #585b70; border-radius: 4px;
            background: transparent; color: #a6adc8;
            font-size: 0.75rem; cursor: pointer;
            text-decoration: none;
        }
        #open-tab:hover { background: #313244; color: #cdd6f4; }
        #viewer { flex: 1; border: none; width: 100%; background: #11111b; }
    </style>
</head>
<body>
    <div id="app">
        <div id="sidebar">
            <div id="sidebar-header">
                GPUI Examples
                <span>{count} available</span>
            </div>
            <div id="example-list">
{buttons}            </div>
        </div>
        <div id="main">
            <div id="toolbar">
                <span id="current-name">{first}</span>
                <a id="open-tab" href="./{first}/" target="_blank">Open in new tab ↗</a>
            </div>
            <iframe id="viewer" src="./{first}/"></iframe>
        </div>
    </div>
    <script>
        const buttons = document.querySelectorAll(\'.example-btn\');
        const viewer  = document.getElementById(\'viewer\');
        const nameEl  = document.getElementById(\'current-name\');
        const openEl  = document.getElementById(\'open-tab\');

        function select(name) {
            buttons.forEach(b => b.classList.toggle(\'active\', b.dataset.name === name));
            viewer.src = \'./\' + name + \'/\';
            nameEl.textContent = name;
            openEl.href = \'./\' + name + \'/\';
            history.replaceState(null, \'\', \'#\' + name);
        }

        buttons.forEach(b => b.addEventListener(\'click\', () => select(b.dataset.name)));

        const hash = location.hash.slice(1);
        if (hash && [...buttons].some(b => b.dataset.name === hash)) {
            select(hash);
        } else {
            select(\'{first}\');
        }
    </script>
</body>
</html>
'

pub fn make_example_html(name &string) string {
	return example_template.replace('{name}', name)
}

pub fn make_gallery_html(examples &[]string) string {
	mut buttons := ''
	for name in examples {
		buttons += '                <button class="example-btn" data-name="${name}">${name}</button>\n'
	}
	first := if examples.len > 0 { examples[0].clone() } else { 'hello_web'.to_owned() }
	count := examples.len.str()
	return render_gallery_template(&buttons, &first, &count)
}

// Rust format! substitutes template tokens once; inserted filenames are literal.
fn render_gallery_template(buttons &string, first &string, count &string) string {
 mut output := strings.new_builder(gallery_template.len + buttons.len)
 mut index := 0
 for index < gallery_template.len {
  if index + 9 <= gallery_template.len && gallery_template[index..index + 9] == '{buttons}' {
   output.write_string(*buttons)
   index += 9
  } else if index + 7 <= gallery_template.len && gallery_template[index..index + 7] == '{first}' {
   output.write_string(*first)
   index += 7
  } else if index + 7 <= gallery_template.len && gallery_template[index..index + 7] == '{count}' {
   output.write_string(*count)
   index += 7
  } else {
   output.write_u8(gallery_template[index])
   index++
  }
 }
 return output.str()
}
