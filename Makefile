VERSION ?= 0.1.0
BUILD ?= 1
CHANNEL ?= stable
REPO ?= vvjfan/RimeGlass

.PHONY: test-core setup-linux setup-macos fetch-rime-ice generate build-mac test-mac install-local make-pkg verify-bundle generate-appcast uninstall

test-core:
	swift test --package-path Packages/RimeGlassCore

setup-linux:
	bash Scripts/setup-linux-dev.sh

setup-macos:
	bash Scripts/setup-macos-dev.sh

fetch-rime-ice:
	bash Scripts/fetch-rime-ice.sh

generate:
	xcodegen generate

build-mac: generate
	xcodebuild build -project RimeGlass.xcodeproj -scheme RimeGlass -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO

test-mac: generate
	xcodebuild test -project RimeGlass.xcodeproj -scheme RimeGlassMacTests -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO

install-local:
	bash Scripts/install-local.sh

make-pkg:
	bash Scripts/make-pkg.sh $(VERSION) $(BUILD)

verify-bundle:
	bash Scripts/verify-bundle.sh \
		--app "build/pkg-root/Library/Input Methods/RimeGlass.app" \
		--pkg "dist/RimeGlass-$(VERSION)-arm64.pkg" \
		--expected-version "$(VERSION)" \
		--expected-build "$(BUILD)"

generate-appcast:
	bash Scripts/generate-appcast.sh \
		--pkg "dist/RimeGlass-$(VERSION)-arm64.pkg" \
		--version "$(VERSION)" \
		--build "$(BUILD)" \
		--download-url "https://github.com/$(REPO)/releases/download/v$(VERSION)/RimeGlass-$(VERSION)-arm64.pkg" \
		--release-notes-url "https://github.com/$(REPO)/releases/tag/v$(VERSION)" \
		--channel "$(CHANNEL)" \
		--output "dist/appcast.xml"

uninstall:
	bash Scripts/uninstall.sh
