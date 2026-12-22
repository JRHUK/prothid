APP = Prothid.app/Contents
BIN = $(APP)/MacOS/Prothid
SWIFT = $(wildcard *.swift)
SPARKLE_VERSION = 2.11.0
SPARKLE = .build/sparkle-$(SPARKLE_VERSION)
SPARKLE_SHA256 = 34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e

$(BIN): $(SWIFT) Info.plist Prothid.icns Makefile $(SPARKLE)/.verified
	mkdir -p $(APP)/MacOS $(APP)/Resources $(APP)/Frameworks
	swiftc -O -whole-module-optimization -target $(shell uname -m)-apple-macosx14.0 -F $(SPARKLE) -Xlinker -rpath -Xlinker @executable_path/../Frameworks $(SWIFT) -o $(BIN)
	cp Info.plist $(APP)/
	cp Prothid.icns $(APP)/Resources/
	cp $(SPARKLE)/LICENSE $(APP)/Resources/Sparkle-License.txt
	rm -rf $(APP)/Frameworks/Sparkle.framework
	ditto $(SPARKLE)/Sparkle.framework $(APP)/Frameworks/Sparkle.framework
	codesign --force --sign - Prothid.app
	codesign --verify --deep --strict Prothid.app

$(SPARKLE)/.verified: Makefile
	mkdir -p $(SPARKLE)
	curl -fsSL --proto '=https' --retry 3 https://github.com/sparkle-project/Sparkle/releases/download/$(SPARKLE_VERSION)/Sparkle-$(SPARKLE_VERSION).tar.xz -o $(SPARKLE)/archive
	echo "$(SPARKLE_SHA256)  $(SPARKLE)/archive" | shasum -a 256 -c -
	tar -xf $(SPARKLE)/archive -C $(SPARKLE)
	codesign --verify --deep --strict $(SPARKLE)/Sparkle.framework
	touch $@

.PHONY: run release publish test-update
run: $(BIN)
	open Prothid.app

release publish test-update: $(BIN)
	/bin/bash release.sh $@ $(SPARKLE)
