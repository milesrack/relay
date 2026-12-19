INSTALL_DIR ?= $(HOME)/Applications

.PHONY: build test run install update fixture smoke integration

build:
	./scripts/build.sh release

test:
	swift run Checks
	python3 -B -m unittest discover -s Tests -p 'test_*.py'

run:
	./scripts/build.sh debug
	open .build/Relay.app

install:
	@test ! -e "$(INSTALL_DIR)/Relay.app" || { echo "Move the existing ~/Applications/Relay.app aside before installing."; exit 1; }
	./scripts/build.sh release
	mkdir -p "$(INSTALL_DIR)"
	ditto dist/Relay.app "$(INSTALL_DIR)/Relay.app"

update:
	bash ./scripts/update.sh

fixture:
	./scripts/build-fixture.sh

smoke:
	./scripts/build.sh debug
	.build/Relay.app/Contents/MacOS/Relay --check-source
	.build/Relay.app/Contents/MacOS/Relay --smoke

integration: fixture
	./scripts/build.sh debug
	.build/Relay.app/Contents/MacOS/Relay --integration
