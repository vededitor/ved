.PHONY: build editor native-demo toolchain check-layout

build: editor

editor:
	bash scripts/build_editor.sh

native-demo:
	bash scripts/build_native_demo.sh

toolchain:
	bash scripts/update_v.sh

check-layout:
	python3 scripts/check_repository_layout.py
