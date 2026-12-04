.PHONY: build app dmg test install install-app uninstall clean

VERSION ?= dev

build:
	go build -ldflags "-X github.com/mathewsboscolo/quartzo/internal/version.Version=$(VERSION)" -o quartzo ./cmd/quartzo

app:
	VERSION=$(VERSION) ./macos/scripts/build-app.sh

dmg:
	VERSION=$(VERSION) ARCHS="arm64 x86_64" ./macos/scripts/build-app.sh
	VERSION=$(VERSION) ./macos/scripts/make-dmg.sh

test:
	go vet ./... && go test ./...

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
	rm -rf quartzo build macos/.build
