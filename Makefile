APP = Prothid.app/Contents
BIN = $(APP)/MacOS/Prothid
SWIFT = $(wildcard *.swift)

$(BIN): $(SWIFT) Info.plist Prothid.icns Fixedsys.ttf ProthidFixed.ttf Makefile
	mkdir -p $(APP)/MacOS $(APP)/Resources
	swiftc -O -whole-module-optimization -target $(shell uname -m)-apple-macosx14.0 $(SWIFT) -o $(BIN)
	cp Info.plist $(APP)/
	cp Prothid.icns Fixedsys.ttf ProthidFixed.ttf $(APP)/Resources/
	codesign --force --sign - Prothid.app
	codesign --verify --strict Prothid.app

.PHONY: run
run: $(BIN)
	open Prothid.app
