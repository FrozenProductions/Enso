ICON_SOURCE := Resources/Icons/AppIcon.png
ICON_OUTPUT := .build/Enso.icns

.PHONY: build run
build: $(ICON_OUTPUT)
	swift build $(SWIFT_FLAGS) -c release
	mkdir -p Enso.app/Contents/MacOS
	cp Resources/Info.plist Enso.app/Contents/
	cp .build/release/Enso Enso.app/Contents/MacOS/
	mkdir -p Enso.app/Contents/Resources/Licenses
	install -m 644 $(ICON_OUTPUT) Enso.app/Contents/Resources/Enso.icns
	# Older in-place builds left a separate status icon in the bundle.
	$(RM) Enso.app/Contents/Resources/MenuIcon.png
	for package in Haze Luminare swiftui-introspect swiftui-variadic-views; do \
		install -m 644 .build/checkouts/$$package/LICENSE* Enso.app/Contents/Resources/Licenses/$$package.txt || exit 1; \
	done
	codesign --force --sign - Enso.app

$(ICON_OUTPUT): $(ICON_SOURCE) Scripts/BuildIcon.swift
	mkdir -p .build
	swift Scripts/BuildIcon.swift $(ICON_SOURCE) $@

run: build
	open -n Enso.app --args --replace-running
