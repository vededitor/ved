.PHONY: build editor native-demo toolchain

build: editor

editor:
	bash scripts/build_editor.sh

native-demo:
	bash scripts/build_native_demo.sh

toolchain:
	bash scripts/update_v.sh
