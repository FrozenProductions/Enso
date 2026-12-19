ICON_SOURCE := Resources/Icons/AppIcon.png
ICON_OUTPUT := .build/Enso.icns

CONFIGURATION := release

.PHONY: build run
build: $(ICON_OUTPUT)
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
	install -m 644 $(ICON_OUTPUT) Enso.app/Contents/Resources/Enso.icns
	# Older in-place builds left a separate status icon in the bundle.
	$(RM) Enso.app/Contents/Resources/MenuIcon.png
	for package in Sparkle Haze Luminare swiftui-introspect swiftui-variadic-views; do \
		install -m 644 .build/checkouts/$$package/LICENSE* Enso.app/Contents/Resources/Licenses/$$package.txt || exit 1; \
	done
	codesign --force --sign - Enso.app

$(ICON_OUTPUT): $(ICON_SOURCE) Scripts/BuildIcon.swift
	mkdir -p .build
	swift Scripts/BuildIcon.swift $(ICON_SOURCE) $@

ifeq ($(ONBOARDING),1)
run: CONFIGURATION := debug
run: ONBOARDING_FLAG := --force-onboarding
endif

run: build
	open -n Enso.app --args --replace-running $(ONBOARDING_FLAG)
