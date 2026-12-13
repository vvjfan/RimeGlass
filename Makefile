.PHONY: test-core setup-linux setup-macos fetch-rime-ice generate build-mac test-mac install-local make-pkg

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
	bash Scripts/make-pkg.sh
