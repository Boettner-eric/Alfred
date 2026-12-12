install: display
	ln -sfn $(PWD) ~/Library/Application\ Support/Alfred/Alfred.alfredpreferences/workflows/user.workflow.display-control

display: display.swift
	swiftc -O display.swift -o display
