package.path = package.path .. ";" .. os.getenv("HOME") .. "/dotfiles/hammerspoon/?.lua"

-- enable intellicence for hammerspoon
hs.loadSpoon('EmmyLua')
require("hs.ipc")

-- window management
require("window_resume")

-- hotkey management
require("hotkey")

-- ime management
require("ime")
