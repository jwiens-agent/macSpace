PREFIX ?= $(HOME)/.local
BINARY := .build/release/macspace

.PHONY: build test install uninstall clean

build:
	swift build -c release

test:
	swift test

install: build
	install -d "$(PREFIX)/bin"
	install -m 755 $(BINARY) "$(PREFIX)/bin/macspace"

uninstall:
	rm -f "$(PREFIX)/bin/macspace"

clean:
	rm -rf .build
