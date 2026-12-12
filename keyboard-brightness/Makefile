install: keyboard
	ln -sfn $(PWD) ~/Library/Application\ Support/Alfred/Alfred.alfredpreferences/workflows/user.workflow.keyboard-brightness

keyboard: keyboard.swift
	swiftc -O keyboard.swift -o keyboard
