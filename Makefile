PROJECT := Conjuror.xcodeproj
SCHEME := Conjuror
DERIVED_DATA_PATH := .derivedData
XCODEBUILD := xcodebuild
ARCH := $(shell uname -m)
XCODEBUILD_ARGS := -project $(PROJECT) -scheme $(SCHEME) -derivedDataPath $(DERIVED_DATA_PATH) -destination 'platform=macOS,arch=$(ARCH)'
SWIFT_FORMAT := swift format
SWIFT_SOURCES := Conjuror ConjurorTests
ARCHIVE_PATH ?= $(DERIVED_DATA_PATH)/Archives/Conjuror.xcarchive
EXPORT_PATH ?= $(DERIVED_DATA_PATH)/Export
NOTARIZATION_PATH ?= $(DERIVED_DATA_PATH)/Notarization
BUILDS_PATH ?= builds
NOTARY_PROFILE ?= conjuror-notary
DIRECT_EXPORT_OPTIONS := export.plist
EXPORTED_APP := $(EXPORT_PATH)/Conjuror.app
ARCHIVED_DSYM := $(ARCHIVE_PATH)/dSYMs/Conjuror.app.dSYM
NOTARIZATION_ARCHIVE := $(NOTARIZATION_PATH)/Conjuror.zip
DEBUG_APP := $(CURDIR)/$(DERIVED_DATA_PATH)/Build/Products/Debug/Conjuror (Dev).app
OPEN_PAREN := (
CLOSE_PAREN := )
# pgrep/pkill take a regex, so escape the parentheses in "(Dev)".
DEBUG_EXECUTABLE_PATTERN := $(subst $(OPEN_PAREN),\$(OPEN_PAREN),$(subst $(CLOSE_PAREN),\$(CLOSE_PAREN),$(DEBUG_APP)))/Contents/MacOS/Conjuror

.PHONY: all build run test archive notarize export zip generate-emoji format lint clean

all: build

build:
	$(XCODEBUILD) $(XCODEBUILD_ARGS) build

run:
	$(XCODEBUILD) $(XCODEBUILD_ARGS) -configuration Debug build
	@/usr/bin/pkill -f -x "$(DEBUG_EXECUTABLE_PATTERN)" 2>/dev/null || true
	@while /usr/bin/pgrep -f -x "$(DEBUG_EXECUTABLE_PATTERN)" >/dev/null; do sleep 0.1; done
	/usr/bin/open -n "$(DEBUG_APP)"

test:
	$(XCODEBUILD) $(XCODEBUILD_ARGS) test

archive:
	rm -rf "$(ARCHIVE_PATH)"
	$(XCODEBUILD) -project $(PROJECT) -scheme $(SCHEME) -configuration Release \
		-destination 'generic/platform=macOS' -archivePath "$(ARCHIVE_PATH)" \
		DEBUG_INFORMATION_FORMAT=dwarf-with-dsym archive
	@test -d "$(ARCHIVE_PATH)/dSYMs/Conjuror.app.dSYM" || \
		(echo "Archive is missing Conjuror.app.dSYM" >&2; exit 1)

notarize: export
	rm -rf "$(NOTARIZATION_PATH)"
	mkdir -p "$(NOTARIZATION_PATH)"
	ditto -c -k --keepParent "$(EXPORTED_APP)" "$(NOTARIZATION_ARCHIVE)"
	xcrun notarytool submit "$(NOTARIZATION_ARCHIVE)" \
		--keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple "$(EXPORTED_APP)"
	xcrun stapler validate "$(EXPORTED_APP)"

export:
	@test -d "$(ARCHIVE_PATH)" || (echo "Missing archive; run 'make archive' first" >&2; exit 1)
	rm -rf "$(EXPORT_PATH)"
	$(XCODEBUILD) -exportArchive -archivePath "$(ARCHIVE_PATH)" \
		-exportPath "$(EXPORT_PATH)" -exportOptionsPlist "$(DIRECT_EXPORT_OPTIONS)" \
		-allowProvisioningUpdates

zip:
	@test -d "$(EXPORTED_APP)" || (echo "Missing exported app; run 'make notarize' first" >&2; exit 1)
	@test -d "$(ARCHIVED_DSYM)" || (echo "Missing dSYM; run 'make archive' first" >&2; exit 1)
	xcrun stapler validate "$(EXPORTED_APP)"
	@version=$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$(EXPORTED_APP)/Contents/Info.plist"); \
	build=$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$(EXPORTED_APP)/Contents/Info.plist"); \
	output="$(BUILDS_PATH)/conjuror-$$version-alpha.$$build.zip"; \
	symbols="$(BUILDS_PATH)/conjuror-$$version-alpha.$$build.dSYM.zip"; \
	mkdir -p "$(BUILDS_PATH)"; \
	rm -f "$$output" "$$symbols"; \
	ditto -c -k --keepParent "$(EXPORTED_APP)" "$$output"; \
	ditto -c -k --keepParent "$(ARCHIVED_DSYM)" "$$symbols"; \
	echo "Created $$output"; \
	echo "Created $$symbols"

generate-emoji:
	node scripts/generate_emoji.js

format:
	$(SWIFT_FORMAT) format --configuration .swift-format --in-place --parallel --recursive $(SWIFT_SOURCES)

lint:
	$(SWIFT_FORMAT) lint --configuration .swift-format --parallel --recursive --strict $(SWIFT_SOURCES)

clean:
	$(XCODEBUILD) $(XCODEBUILD_ARGS) clean

# Separate products keep the optional static archive out of ordinary builds.
BLOOD ?= $(HOME)/.blood/bin/blood
BLOOD_OUT := $(CURDIR)/experiments/blood/.blood/native
BLOOD_ARGS := -project $(PROJECT) -scheme $(SCHEME) -configuration Debug \
	-derivedDataPath .derivedData/blood -destination 'platform=macOS,arch=arm64' \
	'OTHER_SWIFT_FLAGS=$$(inherited) -DBLOOD_CALCULATOR' \
	'SWIFT_INCLUDE_PATHS=$$(inherited) "$(BLOOD_OUT)"' \
	'LIBRARY_SEARCH_PATHS=$$(inherited) "$(BLOOD_OUT)"'

.PHONY: blood-library blood-build blood-test blood-run
blood-library:
	mkdir -p "$(BLOOD_OUT)"
	cd experiments/blood && "$(BLOOD)" build calculator --release --emit staticlib \
		--emit-header "$(BLOOD_OUT)/calc.h" -o "$(BLOOD_OUT)/libcalc.a"
	echo 'module CBloodCalculator { header "calc.h" link "calc" export * }' > "$(BLOOD_OUT)/module.modulemap"

blood-build: blood-library
	$(XCODEBUILD) $(BLOOD_ARGS) build

blood-test: blood-library
	$(XCODEBUILD) $(BLOOD_ARGS) test

blood-run: blood-build
	open -n ".derivedData/blood/Build/Products/Debug/Conjuror (Dev).app" --args --blood-calculator
