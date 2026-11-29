-- Offer the optional Terminal command, then open the interactive preview.
on run
	try
		set tool to quoted form of POSIX path of (path to resource "rename-mac")
		set flag to quoted form of ((POSIX path of (path to home folder)) & ".rename-mac/app-offered-cli")
		set installMessage to ""
		if (do shell script "test -e " & flag & " && echo yes || echo no") is "no" then
			set rememberChoice to true
			activate
			set answer to button returned of (display dialog "Also add the rename-mac command for Terminal?" & return & return & "It goes in ~/.local/bin (or /usr/local/bin) with Tab completion, and adds a few lines to ~/.zshrc." with title "Rename this Mac" buttons {"Not now", "Add command"} default button "Add command" with icon note)
			if answer is "Add command" then
				try
					do shell script "/bin/zsh " & tool & " --install-cli --yes"
					set installMessage to "Terminal command installed. Open a new Terminal window to use rename-mac."
				on error errText
					set rememberChoice to false
					set installMessage to "Couldn't install the Terminal command. " & errText
				end try
			end if
			if rememberChoice then do shell script "mkdir -p ~/.rename-mac && touch " & flag
		end if
		do shell script "RENAME_MAC_INSTALL_MESSAGE=" & quoted form of installMessage & " /bin/zsh " & tool & " --gui"
	on error errText number n
		if n is not -128 and n is not 130 then display alert "Couldn't open the rename preview" message errText as warning
	end try
end run
