.PHONY: app login
app: Glim.app/Contents/MacOS/Glim
	open Glim.app

login: Glim.app/Contents/MacOS/Glim
	Glim.app/Contents/MacOS/Glim --enable-login

Glim.app/Contents/MacOS/Glim: Glim.swift Info.plist
	mkdir -p Glim.app/Contents/MacOS
	cp Info.plist Glim.app/Contents/
	swiftc -swift-version 6 -module-cache-path .module-cache Glim.swift -o $@
	codesign --force --sign - Glim.app
