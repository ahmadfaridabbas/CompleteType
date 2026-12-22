# make         build CompleteType.app for this Mac
# make install build it and copy it to /Applications
# make test    run the tests
# make dmg     build dist/CompleteType-<version>.dmg for other people
# make signing-identity  once: create the certificate that signs releases
# make notarize  after `make dmg` with a Developer ID; see README
APP := CompleteType.app
VERSION := $(shell plutil -extract CFBundleShortVersionString raw Packaging/Info.plist)
DMG := dist/CompleteType-$(VERSION).dmg
BIN = $(shell swift build -c release --show-bin-path)
find-id = $(shell security find-identity -v -p codesigning | grep '$(1)' | grep -oE '[0-9A-F]{40}' | head -1)
# A real certificate keeps the Accessibility permission across rebuilds.
SIGN ?= $(or $(call find-id,Developer ID Application),$(call find-id,Apple Development),-)
# Copies for others use Developer ID or no name at all: a development
# certificate would show your personal details and macOS would not trust it.
# "CompleteType Release" is self-made (see PUBLISHING.md). Updates must carry it.
RELEASE_ID = $(shell security find-identity -p codesigning | grep '"CompleteType Release"' | grep -oE '[0-9A-F]{40}' | head -1)
DIST_SIGN ?= $(or $(call find-id,Developer ID Application),$(RELEASE_ID),-)
ZIP := dist/CompleteType-$(VERSION).zip
FLAGS = $(if $(filter -,$(1)),,$(if $(call find-id,Developer ID Application),--options runtime --timestamp))
NOTARY_PROFILE ?= CompleteType

.PHONY: signing-identity app install test dmg notarize site-art checksum
LLAMA := Vendor/llama.xcframework
LLAMA_URL := https://github.com/ggml-org/llama.cpp/releases/download/b13597/llama-b13597-xcframework.zip
LLAMA_SHA := 0c5eb6015d5622c4f3090847618ec9173bff77d1e713ba92a9e6aac68fb8b99d

app: $(LLAMA) build/AppIcon.icns
	$(call bundle,$(APP),$(SIGN))

define bundle
	swift build -c release --product CompleteType
	rm -rf $(1)
	mkdir -p $(1)/Contents/MacOS $(1)/Contents/Resources $(1)/Contents/Frameworks
	cp "$(BIN)/CompleteType" $(1)/Contents/MacOS/
	strip -S -x $(1)/Contents/MacOS/CompleteType
	cp -R "$(BIN)/llama.framework" $(1)/Contents/Frameworks/
	lipo $(1)/Contents/Frameworks/llama.framework/Versions/A/llama -thin arm64 -output build/llama-arm64
	cp build/llama-arm64 $(1)/Contents/Frameworks/llama.framework/Versions/A/llama
	cp Packaging/Info.plist $(1)/Contents/
	cp build/AppIcon.icns Packaging/Licenses.txt $(1)/Contents/Resources/
	codesign --force $(call FLAGS,$(2)) --sign $(2) $(1)/Contents/Frameworks/llama.framework
	codesign --force $(call FLAGS,$(2)) --sign $(2) $(1)
	codesign --verify --deep --strict $(1)
endef

build/AppIcon.icns: Packaging/icon/main.swift Sources/CompleteType/Glyph.swift
	mkdir -p build
	swiftc -swift-version 5 -o build/make-icon $^
	build/make-icon build/AppIcon.iconset
	iconutil -c icns build/AppIcon.iconset -o $@

install: app
	ditto $(APP) /Applications/CompleteType.app

$(LLAMA):
	mkdir -p build/llama Vendor
	curl -fL --retry 3 -o build/llama/llama.zip $(LLAMA_URL)
	echo "$(LLAMA_SHA)  build/llama/llama.zip" | shasum -a 256 -c
	unzip -q -o build/llama/llama.zip -d build/llama
	mv build/llama/build-apple/llama.xcframework $@
	rm -rf build/llama

test: $(LLAMA)
	swift test

dmg: $(LLAMA) build/AppIcon.icns
	rm -rf build/dmg
	mkdir -p build/dmg dist
	$(call bundle,build/dmg/CompleteType.app,$(DIST_SIGN))
	rm -f $(ZIP)
	ditto -c -k --keepParent build/dmg/CompleteType.app $(ZIP)
	ln -s /Applications build/dmg/Applications
	cp Packaging/ReadMe.txt "build/dmg/Read Me First.txt"
	hdiutil create -quiet -ov -volname CompleteType -srcfolder build/dmg -format UDZO $(DMG)
	# A second copy with the same ID would confuse the permission settings.
	rm -rf build/dmg
	$(MAKE) checksum
	@echo "Built $(DMG) and $(ZIP)"

checksum:
	cd dist && shasum -a 256 $(notdir $(DMG) $(ZIP)) > SHA256SUMS.txt

signing-identity:
	Packaging/signing-identity.sh

site-art:
	mkdir -p build
	swiftc -swift-version 5 -o build/site-art Packaging/site-art/main.swift Sources/CompleteType/Glyph.swift
	build/site-art docs/assets

notarize:
	codesign --force --timestamp --sign $(DIST_SIGN) $(DMG)
	xcrun notarytool submit $(DMG) --keychain-profile $(NOTARY_PROFILE) --wait
	xcrun stapler staple $(DMG)
	$(MAKE) checksum
