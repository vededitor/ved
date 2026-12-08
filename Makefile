.PHONY: build editor native-demo toolchain

V_COMPILER ?= v

build: editor

editor:
	V_COMPILER="$(V_COMPILER)" bash scripts/build_editor.sh

native-demo:
	V_COMPILER="$(V_COMPILER)" bash scripts/build_native_demo.sh

toolchain:
	bash scripts/update_v.sh
