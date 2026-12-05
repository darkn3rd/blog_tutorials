# Compile xhyve from source. It isn't in Homebrew.
#
#   make                    compile both builds and fetch gvproxy into build/
#   make xhyve              xhyve as it is
#   make xhyve-vpnkit       xhyve with HyperKit's VPNKit network card added
#   make gvproxy            fetch gvproxy, which is published as a binary
#   make OUT_DIR=DIR ...    use DIR instead of build/
#   make doctor             check what's needed, and print fixes
#
# This Makefile only compiles. mise.toml clones and downloads, and the rules below run its
# tasks. The tutorials run this for you, with OUT_DIR set to their build/ folder.

OUT_DIR ?= build
override OUT_DIR := $(abspath $(OUT_DIR))

XHYVE_SRC := $(OUT_DIR)/xhyve-src
XHYVE_VPNKIT_SRC := $(OUT_DIR)/xhyve-vpnkit-src
MISE ?= mise
MISE_RUN = command -v $(MISE) >/dev/null || { echo "mise is missing; install it with: brew install mise" >&2; exit 1; }; \
	OUT_DIR=$(OUT_DIR) $(MISE) run

# Without the hypervisor entitlement macOS denies xhyve the Hypervisor framework.
SIGN = codesign --force -s - --entitlements hypervisor.entitlements
# -w because current clang rejects the old code's warnings
BUILD = $(MAKE) -C $(1) clean >/dev/null && $(MAKE) -C $(1) CFLAGS_WARN=-w

.DELETE_ON_ERROR:
.PHONY: all xhyve xhyve-vpnkit gvproxy doctor

all: xhyve xhyve-vpnkit gvproxy
xhyve: $(OUT_DIR)/xhyve
xhyve-vpnkit: $(OUT_DIR)/xhyve-vpnkit
gvproxy: $(OUT_DIR)/gvproxy

$(OUT_DIR)/xhyve: hypervisor.entitlements
	@test "$$(uname -m)" = x86_64 || { echo "xhyve only runs on Intel Macs." >&2; exit 1; }
	mkdir -p $(OUT_DIR)
	@$(MISE_RUN) fetch:xhyve
	$(call BUILD,$(XHYVE_SRC))
	cp $(XHYVE_SRC)/build/xhyve $@
	$(SIGN) $@

$(OUT_DIR)/xhyve-vpnkit: hypervisor.entitlements vpnkit.patch
	@test "$$(uname -m)" = x86_64 || { echo "xhyve only runs on Intel Macs." >&2; exit 1; }
	mkdir -p $(OUT_DIR)
	@$(MISE_RUN) fetch:xhyve-vpnkit
	$(call BUILD,$(XHYVE_VPNKIT_SRC))
	cp $(XHYVE_VPNKIT_SRC)/build/xhyve $@
	$(SIGN) $@

$(OUT_DIR)/gvproxy:
	mkdir -p $(OUT_DIR)
	@$(MISE_RUN) fetch:gvproxy

doctor:
	@OUT_DIR=$(OUT_DIR) ./doctor
