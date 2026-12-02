-- Dashboard: alpha-nvim (startify theme), same as old-nvim
local startify = require("alpha.themes.startify")
startify.file_icons.provider = "devicons"
require("alpha").setup(startify.config)
