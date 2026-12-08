module tserrorcountbench

import strings

// Return the rebuilt owner for reassignment, preserving non-overlapping matches.
pub fn replace_nth_occurrences(source &string, needle &string, replacement &string, every int, max_replacements int) string {
 assert every > 0
 // All source call sites supply nonempty needles; an empty Rust needle would
 // leave the cursor unchanged and loop indefinitely.
 assert needle.len > 0
 mut rebuilt := strings.new_builder(source.len)
 mut cursor := 0
 mut seen := 0
 mut replaced := 0
 for cursor <= source.len {
  start := source.index_after(*needle, cursor) or { break }
  end := start + needle.len
  rebuilt.write_string(source[cursor..start])
  if seen % every == 0 && replaced < max_replacements {
   rebuilt.write_string(*replacement)
   replaced++
  } else { rebuilt.write_string(*needle) }
  seen++
  cursor = end
 }
 rebuilt.write_string(source[cursor..])
 return rebuilt.str()
}

fn decimal_ratio(index int) string {
 if index % 10 == 0 { return '${index / 10}' }
 return '${index / 10}.${index % 10}'
}

pub fn rust_source(count int) string {
 assert count >= 0
 mut source := strings.new_builder(119)
 source.write_string('pub struct Counter {\n    value: usize,\n}\n\nimpl Counter {\n    pub fn new() -> Self {\n        Self { value: 0 }\n    }\n}\n\n')
 for index in 0 .. count {
  source.write_string('pub fn compute_value_${index}(input: usize) -> usize {\n    let mut total = input;\n    for offset in 0..32 {\n        total += offset + ${index};\n    }\n    if total % 2 == 0 {\n        total / 2\n    } else {\n        total * 3 + 1\n    }\n}\n\n')
 }
 return source.str()
}

pub fn rust_source_with_errors(count int) string {
 mut source := rust_source(count)
 needle := '    if total % 2 == 0 {\n'
 replacement := '    if total % 2 == 0 \n'
 source = replace_nth_occurrences(&source, &needle, &replacement, 17, 48)
 return source
}

pub fn python_source(count int) string {
 assert count >= 0
 mut source := strings.new_builder(72)
 source.write_string('class Counter:\n    def __init__(self) -> None:\n        self.value = 0\n\n\n')
 for index in 0 .. count {
  source.write_string('def compute_value_${index}(input_value: int) -> int:\n    total = input_value\n    for offset in range(32):\n        total += offset + ${index}\n    if total % 2 == 0:\n        return total // 2\n    return total * 3 + 1\n\n')
 }
 return source.str()
}

pub fn python_source_with_errors(count int) string {
 mut source := python_source(count)
 needle := '    if total % 2 == 0:\n'
 replacement := '    if total % 2 == 0\n'
 source = replace_nth_occurrences(&source, &needle, &replacement, 19, 48)
 return source
}

pub fn go_source(count int) string {
 assert count >= 0
 mut source := strings.new_builder(108)
 source.write_string('package bench\n\ntype Counter struct {\n\tvalue int\n}\n\nfunc NewCounter() Counter {\n\treturn Counter{value: 0}\n}\n\n')
 for index in 0 .. count {
  source.write_string('func ComputeValue${index}(inputValue int) int {\n\ttotal := inputValue\n\tfor offset := 0; offset < 32; offset++ {\n\t\ttotal += offset + ${index}\n\t}\n\tif total%2 == 0 {\n\t\treturn total / 2\n\t}\n\treturn total*3 + 1\n}\n\n')
 }
 return source.str()
}

pub fn go_source_with_errors(count int) string {
 mut source := go_source(count)
 needle := '\tfor offset := 0; offset < 32; offset++ {\n'
 replacement := '\tfor offset := 0; offset < 32; offset++ \n'
 source = replace_nth_occurrences(&source, &needle, &replacement, 17, 48)
 return source
}

pub fn typescript_source(count int) string {
 assert count >= 0
 mut source := strings.new_builder(108)
 source.write_string('export type Counter = { value: number };\n\nexport function newCounter(): Counter {\n  return { value: 0 };\n}\n\n')
 for index in 0 .. count {
  source.write_string('export function computeValue${index}(inputValue: number): number {\n  let total = inputValue;\n  for (let offset = 0; offset < 32; offset += 1) {\n    total += offset + ${index};\n  }\n  return total % 2 === 0 ? total / 2 : total * 3 + 1;\n}\n\n')
 }
 return source.str()
}

pub fn typescript_source_with_errors(count int) string {
 mut source := typescript_source(count)
 needle := '  return total % 2 === 0 ? total / 2 : total * 3 + 1;\n'
 replacement := '  return total % 2 === 0 ? total / 2 : ;\n'
 source = replace_nth_occurrences(&source, &needle, &replacement, 17, 64)
 return source
}

pub fn tsx_source(count int) string {
 assert count >= 0
 mut source := strings.new_builder(298)
 source.write_string('type ItemProps = { index: number; label: string };\n\nfunction Item({ index, label }: ItemProps) {\n  return <li data-index={index}>{label}</li>;\n}\n\nexport function App() {\n  return <section><ul>{[0, 1, 2].map((value) => <Item key={value} index={value} label={`item-\${value}`} />)}</ul></section>;\n}\n\n')
 for index in 0 .. count {
  source.write_string('export function Widget${index}(): JSX.Element {\n  const items = Array.from({ length: 16 }, (_, value) => value + ${index});\n  return (\n    <div className="widget-${index}">\n      <h2>Widget ${index}</h2>\n      <ul>\n        {items.map((value) => (\n          <Item key={value} index={value} label={`widget-${index}-\${value}`} />\n        ))}\n      </ul>\n    </div>\n  );\n}\n\n')
 }
 return source.str()
}

pub fn tsx_source_with_errors(count int) string {
 mut source := tsx_source(count)
 needle := '  const items = Array.from({ length: 16 }, (_, value) => value + '
 replacement := '  const items = Array.from({ length: 16 }, (_, value) => ); // '
 source = replace_nth_occurrences(&source, &needle, &replacement, 11, 32)
 return source
}

pub fn json_source(count int) string {
 assert count >= 0
 mut source := strings.new_builder(15)
 source.write_string('{\n  "items": [\n')
 for index in 0 .. count {
  suffix := if index + 1 == count { '' } else { ',' }
  source.write_string('    {\n      "id": ${index},\n      "name": "item-${index}",\n      "enabled": true,\n      "tags": ["alpha", "beta", "gamma"],\n      "metrics": { "count": ${index * 3 + 1}, "ratio": ${decimal_ratio(index)} }\n    }${suffix}\n')
 }
 source.write_string('  ]\n}\n')
 return source.str()
}

pub fn json_source_with_errors(count int) string {
 mut source := json_source(count)
 needle := '      "enabled": true,\n'
 replacement := '      "enabled": ,\n'
 source = replace_nth_occurrences(&source, &needle, &replacement, 23, 64)
 return source
}

pub fn yaml_source(count int) string {
 assert count >= 0
 mut source := strings.new_builder(1)
 source.write_string('')
 for index in 0 .. count {
  source.write_string('- id: ${index}\n  name: item-${index}\n  enabled: true\n  tags:\n    - alpha\n    - beta\n    - gamma\n  metrics:\n    count: ${index * 3 + 1}\n    ratio: ${decimal_ratio(index)}\n')
 }
 return source.str()
}

pub fn yaml_source_with_errors(count int) string {
 mut source := yaml_source(count)
 needle := '    count: '
 replacement := '    count '
 source = replace_nth_occurrences(&source, &needle, &replacement, 23, 64)
 return source
}

pub fn css_source(count int) string {
 assert count >= 0
 mut source := strings.new_builder(1)
 source.write_string('')
 for index in 0 .. count {
  source.write_string('.widget-${index} {\n  display: grid;\n  grid-template-columns: repeat(4, minmax(0, 1fr));\n  gap: 12px;\n  padding: 8px;\n  color: rgb(${(index * 17) % 255}, ${(index * 31) % 255}, ${(index * 47) % 255});\n}\n\n.widget-${index} > .item-${index} {\n  border: 1px solid rgba(0, 0, 0, 0.15);\n  background: linear-gradient(90deg, #fff, #eef);\n}\n\n')
 }
 return source.str()
}

pub fn css_source_with_errors(count int) string {
 mut source := css_source(count)
 needle := '  gap: 12px;\n'
 replacement := '  gap 12px;\n'
 source = replace_nth_occurrences(&source, &needle, &replacement, 29, 64)
 return source
}
