APP = Prothid.app/Contents
BIN = $(APP)/MacOS/Prothid
SWIFT = $(wildcard *.swift)
SPARKLE_VERSION = 2.11.0
SPARKLE = .build/sparkle-$(SPARKLE_VERSION)
SPARKLE_SHA256 = 34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e

$(BIN): $(SWIFT) Info.plist Prothid.icns $(wildcard Icons/*.png) Makefile release.sh $(SPARKLE)/.verified-$(SPARKLE_SHA256)
	/bin/bash release.sh local $(SPARKLE)

$(SPARKLE)/.verified-$(SPARKLE_SHA256):
	mkdir -p $(SPARKLE)
	curl -fsSL --proto '=https' --retry 3 https://github.com/sparkle-project/Sparkle/releases/download/$(SPARKLE_VERSION)/Sparkle-$(SPARKLE_VERSION).tar.xz -o $(SPARKLE)/archive
	echo "$(SPARKLE_SHA256)  $(SPARKLE)/archive" | shasum -a 256 -c -
	tar -xf $(SPARKLE)/archive -C $(SPARKLE)
	codesign --verify --deep --strict $(SPARKLE)/Sparkle.framework
	touch $@

.PHONY: run release publish test-update
run: $(BIN)
	open Prothid.app

release publish test-update: $(SPARKLE)/.verified-$(SPARKLE_SHA256)
	/bin/bash release.sh $@ $(SPARKLE)
