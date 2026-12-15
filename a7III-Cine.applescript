-- a7 III Cine: double-click to apply or revert ALL RAM mods to the Sony a7 III.
-- The claim race runs in a Terminal window (live progress) and this app quits.
-- RAM-only, battery pull reverts.
set runsh to (POSIX path of (path to home folder)) & "a7iii-encoder-mods/run.sh"

activate

set modeList to {"Apply ALL mods (RAM)  —  4K 4:2:2 10-bit (25p) + HD 4:2:2 10-bit (25p) + HD 194M (24-60p) + 100p 300M + 120p + short GOP", "Make PERMANENT  —  flash ALL framerates 4:2:2 10-bit (PAL 4K25/HD25/50/100p + NTSC 4K24/30/HD24/30/60/120p); survives battery pull", "Revert RAM mods to stock", "Revert FLASH to stock (undo Make PERMANENT)"}

set chosen to choose from list modeList with title "a7 III Cine" with prompt "Camera ON, USB = Mass Storage, plugged in.

Pick one. A Terminal window opens: flip power OFF->ON until it says CLAIMED.
RAM mods revert on battery pull. PERMANENT writes flash (recovery = Revert FLASH, or a Sony firmware update)." default items {item 1 of modeList} OK button name "Apply" cancel button name "Cancel"
if chosen is false then return
set c to item 1 of chosen

if c starts with "Apply ALL" then
	set cmd to "all"
else if c starts with "Make PERMANENT" then
	set cmd to "flash-all"
else if c starts with "Revert FLASH" then
	set cmd to "flash-all-off"
else
	set cmd to "all-off"
end if

-- Run in a visible Terminal: live race progress, and this app exits now.
-- Call run.sh by exact path: the NOPASSWD rule (/etc/sudoers.d/a7iii-race) matches only that.
set shellCmd to "clear; echo 'a7 III Cine: " & cmd & "'; echo 'Flip camera POWER OFF->ON every ~2s until it says CLAIMED, then leave it ON.'; echo; sudo " & quoted form of runsh & " " & cmd & "; echo; echo 'VERDICT READY = done (or NOCHANGE = already set). ABORT = battery-pull 10s and retry. Then: unplug, power OFF 5s, ON, shoot.'"
tell application "Terminal"
	activate
	do script shellCmd
end tell
