.PHONY: build app dmg test test-swift ios ios-typecheck install install-app uninstall clean

ifeq ($(origin VERSION), undefined)
GIT_SHA := $(shell git rev-parse --short HEAD 2>/dev/null)
GIT_DIRTY := $(shell git status --porcelain 2>/dev/null | head -n 1)
VERSION := dev-$(or $(GIT_SHA),local)$(if $(GIT_DIRTY),-$(shell date +%Y%m%d%H%M%S))
endif

build:
	go build -ldflags "-X github.com/mathewsboscolo/quartzo/internal/version.Version=$(VERSION)" -o quartzo ./cmd/quartzo

app:
	VERSION=$(VERSION) ./macos/scripts/build-app.sh

dmg:
	VERSION=$(VERSION) ARCHS="arm64 x86_64" ./macos/scripts/build-app.sh
	VERSION=$(VERSION) ./macos/scripts/make-dmg.sh

test:
	go vet ./... && go test ./...

test-swift:
	./shared/scripts/checks.sh

ios:
	@test -n "$(QUARTZO_TEAM_ID)" || { echo "set QUARTZO_TEAM_ID to your Apple Developer team ID"; exit 1; }
	cd ios && QUARTZO_TEAM_ID=$(QUARTZO_TEAM_ID) xcodegen generate
	open ios/Quartzo.xcodeproj

ios-typecheck:
	./ios/scripts/typecheck.sh

install-app: app
	rm -rf /Applications/Quartzo.app
	cp -R build/Quartzo.app /Applications/
	open /Applications/Quartzo.app

install: build
	sudo ./quartzo install

uninstall:
	sudo /Library/PrivilegedHelperTools/com.quartzo.daemon uninstall
	rm -rf /Applications/Quartzo.app

clean:
	rm -rf quartzo build macos/.build ios/Quartzo.xcodeproj
