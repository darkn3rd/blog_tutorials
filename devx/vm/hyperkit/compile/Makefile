# Compile HyperKit, vpnkit and DataKit from source, and download gvproxy. None is in Homebrew.
#
#   make                    compile all three and fetch gvproxy into build/
#   make hyperkit           compile one
#   make gvproxy            fetch gvproxy, which is published as a binary
#   make OUT_DIR=DIR ...    compile into DIR instead
#   make doctor             check what's needed, and print fixes
#
# This Makefile only compiles. mise.toml clones the sources and sets up opam, and the rules
# below run its tasks. The tutorials run this for you, with OUT_DIR set to their build/ folder.

OUT_DIR ?= build
# opam needs an absolute path
override OUT_DIR := $(abspath $(OUT_DIR))

HYPERKIT_SRC := $(OUT_DIR)/hyperkit-src
VPNKIT_SRC := $(OUT_DIR)/vpnkit-src
DATAKIT_SRC := $(OUT_DIR)/datakit-src
# For building HyperKit's own sources. `make -n` still runs recipe lines that say $(MAKE),
# and these would fail before the sources are cloned, so they go through another name.
SUBMAKE = $(MAKE)
MISE ?= mise
MISE_RUN = command -v $(MISE) >/dev/null || { echo "mise is missing; install it with: brew install mise" >&2; exit 1; }; \
	OUT_DIR=$(OUT_DIR) $(MISE) run

.DELETE_ON_ERROR:
.PHONY: all hyperkit vpnkit datakit gvproxy doctor

all: hyperkit vpnkit datakit gvproxy
hyperkit: $(OUT_DIR)/hyperkit
vpnkit: $(OUT_DIR)/vpnkit
datakit: $(OUT_DIR)/datakit
gvproxy: $(OUT_DIR)/gvproxy

# HyperKit's own build signs it with the hypervisor entitlement. -w because current clang
# rejects the old code's warnings.
$(OUT_DIR)/hyperkit:
	@test "$$(uname -m)" = x86_64 || { echo "HyperKit only runs on Intel Macs." >&2; exit 1; }
	mkdir -p $(OUT_DIR)
	@$(MISE_RUN) fetch:hyperkit
	$(SUBMAKE) -C $(HYPERKIT_SRC) clean >/dev/null
	$(SUBMAKE) -C $(HYPERKIT_SRC) CFLAGS_WARN=-w
	cp $(HYPERKIT_SRC)/build/hyperkit $@

# vpnkit publishes no binaries. The first setup installs an OCaml compiler and libraries, which
# takes several minutes.
$(OUT_DIR)/vpnkit:
	mkdir -p $(OUT_DIR)
	@$(MISE_RUN) setup:vpnkit
	cd $(VPNKIT_SRC) && \
	export OPAMROOT=$(OUT_DIR)/opam OPAMCOLOR=never && \
	eval "$$(opam env --switch=./ --set-switch)" && \
	dune build --profile release @install
	cp $(VPNKIT_SRC)/_build/install/default/bin/vpnkit $@

# DataKit publishes no binaries either, and needs its own, older OCaml compiler. -p builds only
# the datakit package; setup:datakit installs everything it depends on.
$(OUT_DIR)/datakit:
	mkdir -p $(OUT_DIR)
	@$(MISE_RUN) setup:datakit
	cd $(DATAKIT_SRC) && \
	export OPAMROOT=$(OUT_DIR)/opam OPAMCOLOR=never && \
	eval "$$(opam env --switch=./ --set-switch)" && \
	dune build -p datakit
	cp -f $(DATAKIT_SRC)/_build/default/src/datakit/bin/main.exe $@

$(OUT_DIR)/gvproxy:
	mkdir -p $(OUT_DIR)
	@$(MISE_RUN) fetch:gvproxy

doctor:
	@OUT_DIR=$(OUT_DIR) ./doctor
