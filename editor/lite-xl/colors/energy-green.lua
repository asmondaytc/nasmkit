-- energy-green.lua - a Lite XL colour theme: neon green on black
-- (inspired by the colours of a well-known green-and-black energy drink can)
-- nasmkit's default theme; see editor/lite-xl/nasmkit.lua for how to turn
-- it off (config.plugins.nasmkit.theme = false) or pick another one.
local style = require "core.style"
local common = require "core.common"

-- the palette
local black      = "#0a0b09"
local black2     = "#060705"     -- tree view, side panels
local black3     = "#121510"     -- command view, menus
local green      = "#8fd400"     -- the signature bright green
local neon       = "#b6ff2e"     -- brightest: labels, caret
local lime       = "#d6f59a"     -- pale lime: registers
local deep       = "#5fa316"     -- deeper green: data directives
local olive      = "#73806a"     -- comments
local grey       = "#c4ccbd"     -- plain text
local white      = "#f2f5ee"     -- numbers

style.background = { common.color(black) }      -- the editor
style.background2 = { common.color(black2) }    -- tree view
style.background3 = { common.color(black3) }    -- command view
style.text = { common.color(grey) }
style.caret = { common.color(neon) }
style.accent = { common.color(green) }
style.dim = { common.color "#55604e" }
style.divider = { common.color "#1d2418" }
style.selection = { common.color "#263d10" }
style.line_number = { common.color "#4f5c45" }
style.line_number2 = { common.color(green) }   -- the line with the caret
style.line_highlight = { common.color "#11170c" }
style.scrollbar = { common.color "#2b3d1a" }
style.scrollbar2 = { common.color "#4d7a1c" }  -- hovered
style.scrollbar_track = { common.color(black2) }
style.nagbar = { common.color "#a8e000" }
style.nagbar_text = { common.color(black) }
style.nagbar_dim = { common.color "rgba(0, 0, 0, 0.55)" }
style.drag_overlay = { common.color "rgba(143, 212, 0, 0.12)" }
style.drag_overlay_tab = { common.color(green) }
style.good = { common.color(green) }
style.warn = { common.color "#f2d43a" }
style.error = { common.color "#ff5a4d" }
style.modified = { common.color(neon) }

style.syntax["normal"] = { common.color(grey) }
style.syntax["symbol"] = { common.color(grey) }     -- macros, names
style.syntax["comment"] = { common.color(olive) }
style.syntax["keyword"] = { common.color(green) }   -- instructions, %directives
style.syntax["keyword2"] = { common.color(deep) }   -- db, dq, equ, times
style.syntax["number"] = { common.color(white) }
style.syntax["literal"] = { common.color(lime) }    -- registers
style.syntax["string"] = { common.color "#d9e85f" }
style.syntax["operator"] = { common.color "#9fb38f" }
style.syntax["function"] = { common.color(neon) }   -- labels

style.log["INFO"]  = { icon = "i", color = style.text }
style.log["WARN"]  = { icon = "!", color = style.warn }
style.log["ERROR"] = { icon = "!", color = style.error }

return style
