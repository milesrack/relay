INSTALL_DIR ?= $(HOME)/Applications

.PHONY: build test run install fixture

build:
	./scripts/build.sh release

test:
	swift run Checks

run:
	./scripts/build.sh debug
	open .build/Relay.app

install:
	@test ! -e "$(INSTALL_DIR)/Relay.app" || { echo "Move the existing ~/Applications/Relay.app aside before installing."; exit 1; }
	./scripts/build.sh release
	mkdir -p "$(INSTALL_DIR)"
	ditto dist/Relay.app "$(INSTALL_DIR)/Relay.app"

fixture:
	./scripts/build-fixture.sh
