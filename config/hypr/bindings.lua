-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- This example replaces the default file manager with Flea.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

local mainMod = "SUPER"

o.bind(mainMod .. " + D", "Apps menu", "omarchy-menu toggle apps")

local motions = {
	{ key = "h", dir = "left", mov = "left" },
	{ key = "j", dir = "down", mov = "below" },
	{ key = "k", dir = "up", mov = "above" },
	{ key = "l", dir = "right", mov = "right" },
}

for _, motion in pairs(motions) do
	hl.unbind("SUPER + " .. motion.key) -- unbind mod + hjkl
	hl.unbind("SUPER + " .. motion.dir) -- unbind mod + arrow keys
	hl.unbind("SUPER + SHIFT + " .. motion.dir) -- unbind mod shift + arrow keys

	o.bind(
		mainMod .. " + " .. string.upper(motion.key),
		"Focus on " .. motion.mov .. " window",
		hl.dsp.focus({ direction = motion.dir })
	)
	o.bind(
		mainMod .. " + SHIFT + " .. string.upper(motion.key),
		"Swap window " .. motion.mov,
		hl.dsp.window.swap({ direction = motion.dir })
	)
end

hl.unbind(mainMod .. " + W")

o.rebind(mainMod .. " + SHIFT + SLASH", "Keybindings", "omarchy-menu-keybindings")

o.rebind(mainMod .. " + ALT + L", "Cycle workspace layout", "omarchy-hyprland-workspace-layout-toggle")

-- The preinstalled bindings are off: the remove-preinstalls step writes the
-- marker that turns every one of them off, so the ones that are still wanted
-- are added here.
o.bind(mainMod .. " + SHIFT + Q", "Calculator", "omacalc")
o.bind("XF86Calculator", "Calculator", "omacalc")
o.bind(mainMod .. " + SHIFT + W", "Omawrite", { launch = "omawrite" })
o.bind(mainMod .. " + SHIFT + ALT + M", "Music TUI", { tui = "cliamp", focus = true })
o.bind(mainMod .. " + SHIFT + ALT + G", "WhatsApp", { webapp = "https://web.whatsapp.com/", focus = true })
o.bind(mainMod .. " + ALT + RETURN", "Tmux", { omarchy = "terminal-tmux" })
o.bind(mainMod .. " + SHIFT + PRINT", "Read QR code", "omarchy-capture-qr")

-- flea --default: begin. Written by `flea --default`; `flea --default off` removes the block whole.
hl.unbind("SUPER + SHIFT + F")
o.bind("SUPER + SHIFT + F", "File manager", { launch = "flea --gui" })
hl.unbind("SUPER + ALT + SHIFT + F")
o.bind("SUPER + ALT + SHIFT + F", "File manager (cwd)", { launch = 'flea --gui "$(omarchy-cmd-terminal-cwd)"' })
-- flea --default: end.

-- flea --picker: begin. Written by `flea --picker`; `flea --picker off` removes the block whole.
o.window("com.thisisgm.flea.picker", { tag = "+floating-window" })
-- flea --picker: end.
