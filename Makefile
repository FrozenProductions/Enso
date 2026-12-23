ICON_NAME := AppIcon
ICON_SOURCE := Resources/Icons/$(ICON_NAME).icon
ICON_PLIST := .build/$(ICON_NAME).plist

CONFIGURATION := release

.PHONY: build run
build: $(ICON_SOURCE)
	swift build $(SWIFT_FLAGS) -c $(CONFIGURATION)
	mkdir -p Enso.app/Contents/MacOS
	cp Resources/Info.plist Enso.app/Contents/
ifdef VERSION
	plutil -replace CFBundleShortVersionString -string "$(VERSION)" Enso.app/Contents/Info.plist
	plutil -replace CFBundleVersion -string "$(VERSION)" Enso.app/Contents/Info.plist
endif
	mkdir -p Enso.app/Contents/Frameworks
	ditto .build/$(CONFIGURATION)/Sparkle.framework Enso.app/Contents/Frameworks/Sparkle.framework
	cp .build/$(CONFIGURATION)/Enso Enso.app/Contents/MacOS/
	mkdir -p Enso.app/Contents/Resources/Licenses
	xcrun actool "$(ICON_SOURCE)" --app-icon "$(ICON_NAME)" \
		--platform macosx --target-device mac \
		--minimum-deployment-target "$$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)" \
		--compile Enso.app/Contents/Resources --output-partial-info-plist $(ICON_PLIST)
	/usr/libexec/PlistBuddy -c "Merge $(ICON_PLIST)" Enso.app/Contents/Info.plist
	# Remove icons left by older in-place builds.
	$(RM) Enso.app/Contents/Resources/MenuIcon.png Enso.app/Contents/Resources/Enso.icns
	for package in Sparkle Haze Luminare swiftui-introspect swiftui-variadic-views; do \
		install -m 644 .build/checkouts/$$package/LICENSE* Enso.app/Contents/Resources/Licenses/$$package.txt || exit 1; \
	done
	codesign --force --sign - Enso.app

ifeq ($(ONBOARDING),1)
run: CONFIGURATION := debug
run: ONBOARDING_FLAG := --force-onboarding
endif

run: build
	open -n Enso.app --args --replace-running $(ONBOARDING_FLAG)
