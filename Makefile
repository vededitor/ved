.PHONY: build editor native-demo toolchain

build: editor

editor: toolchain
	V_COMPILER="$(CURDIR)/build/toolchain/v/v" bash scripts/build_editor.sh

native-demo: toolchain
	V_COMPILER="$(CURDIR)/build/toolchain/v/v" bash scripts/build_native_demo.sh

toolchain:
	bash scripts/update_v.sh
