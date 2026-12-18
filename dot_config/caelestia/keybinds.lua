-- User keybind overrides
local vars = require("variables")

local launchHere        = "SUPER + ALT"
local variant           = "SUPER + SHIFT"
local variantLaunchHere = "SUPER + ALT + SHIFT"
local navToWorkspace 	= "SUPER + CTRL"
local hyper             = "SUPER + CTRL + ALT + SHIFT"


-- local function has_monitor(dir)
--     local cur = hl.get_active_monitor()
--     if not cur then return false end
--     for _, m in ipairs(hl.get_monitors()) do
--         if (dir == "l" and m.x < cur.x) or (dir == "r" and m.x > cur.x) then
--             return true
--         end
--     end
--     return false
-- end
-- 
-- local function move_to_monitor(dir)
--     return function()
--         if has_monitor(dir) and hl.get_active_window() then
--             hl.dispatch(hl.dsp.window.move({ monitor = dir }))
--         end
--     end
-- end

-- Send Shortcuts
-- ==============
-- Hyper + 1-9  
for i = 10, 18 do -- keycodes for number keys 1-9
	hl.bind(hyper .. " + code:" .. tostring(i), function()
		hl.dispatch(hl.dsp.send_shortcut({ mods = "", key = "code:" .. tostring(i), window = "class:antigravity" }) )
		hl.dispatch(hl.dsp.send_shortcut({ mods = "", key = "Return", window = "class:antigravity" }) )
	end )
end

hl.bind(hyper .. " + equal", hl.dsp.pass({ window = "class:" .. vars.editor }))
hl.bind(hyper .. " + minus", hl.dsp.pass({ window = "class:" .. vars.editor }))



-- Window Actions
-- ==============
-- Fullscreen
hl.unbind("SCROLL_LOCK")
hl.bind("SCROLL_LOCK", hl.dsp.window.fullscreen(), { locked = true })

-- Resize
hl.unbind(	"SUPER + equal")
hl.bind(	"SUPER + equal", 		hl.dsp.window.resize({ x = 100, y = 0, relative = true }), { repeating = true })
hl.unbind(	variant .. " + equal")
hl.bind(	variant .. " + equal", 	hl.dsp.window.resize({ x = 0, y = 100, relative = true }), { repeating = true })
hl.unbind(	"SUPER + minus")
hl.bind(	"SUPER + minus", 		hl.dsp.window.resize({ x = -100, y = 0, relative = true }), { repeating = true })
hl.unbind(	variant .. " + minus")
hl.bind(	variant .. " + minus", 	hl.dsp.window.resize({ x = 0, y = -100, relative = true }), { repeating = true })

-- Navigate Between Workspaces
hl.unbind( 	navToWorkspace .. " + up" )
hl.bind(	navToWorkspace .. " + up", 	hl.dsp.focus( { workspace = "r-0" } ) )
hl.unbind( 	navToWorkspace .. " + down" )
hl.bind(	navToWorkspace .. " + down", hl.dsp.focus( { workspace = "r+0" } ) )

hl.unbind( 	navToWorkspace .. " + left" )
hl.bind(	navToWorkspace .. " + left", hl.dsp.focus( { monitor = "l" } ) )
hl.unbind( 	navToWorkspace .. " + right" )
hl.bind(	navToWorkspace .. " + right", hl.dsp.focus( { monitor = "r" } ) )


local function adjacent_monitor( dir )
    local cur = hl.get_active_monitor()
    if not cur or ( dir ~= "l" and dir ~= "r" ) then return nil end

    local sign = ( dir == "r" ) and 1 or -1
    local function comes_first( a, b )
        if a.x ~= b.x then
            return ( a.x * sign ) < ( b.x * sign )
        end
        return math.abs( a.y - cur.y ) < math.abs( b.y - cur.y )
    end

    local nearest, wrap
    for _, m in ipairs( hl.get_monitors() ) do
        if not m.disabled then
            if ( ( m.x - cur.x ) * sign > 0 ) and ( not nearest or comes_first( m, nearest ) ) then
                nearest = m
            end
            if not wrap or comes_first( m, wrap ) then
                wrap = m
            end
        end
    end

    return nearest or wrap
end

local function move_to_monitor( dir )
    return function()
        local cur = hl.get_active_monitor()
        local target = adjacent_monitor( dir )
        if target and cur and target.name ~= cur.name and hl.get_active_window() then
            hl.dispatch( hl.dsp.window.move( { monitor = target } ) )
        end
    end
end

-- Move Window To Workspace / Monitor
hl.unbind(	launchHere .. " + up")
hl.bind(	launchHere .. " + up", hl.dsp.window.move( { workspace = "r-1" } ), { locked = true } )
hl.unbind(	launchHere .. " + down")
hl.bind(	launchHere .. " + down", hl.dsp.window.move( { workspace = "r+1" } ), { locked = true } )
hl.unbind(	launchHere .. " + left")
hl.bind(	launchHere .. " + left", move_to_monitor("l"), { locked = true } )
hl.unbind(	launchHere .. " + right")
hl.bind(	launchHere .. " + right", move_to_monitor("r"), { locked = true } )
-- Float
-- hl.unbind("SYSREQ")
-- hl.bind("SYS_RQ", hl.dsp.window.float(), { locked = true })


-- Pointer Speed (F13 to slow down, Shift+F13 to restore)
-- Kanata and ZMK natively send F13 on press, and Shift+F13 on physical release, 
-- bypassing Hyprland's bindr suppression completely!
local f13_mods = {
    "", "CTRL + ", "ALT + ", "SUPER + ",
    "CTRL + ALT + ", "CTRL + SUPER + ", "ALT + SUPER + ",
    "CTRL + ALT + SUPER + "
}

for _, mod in ipairs(f13_mods) do
    -- Slow down cursor when F13 is pressed (Kanata hold)
    -- Key repeat speed is handled by the caelestia-repeat daemon, not Hyprland
    hl.bind(mod .. "F13", function()
        hl.config({ input = { sensitivity = -1.0 } })
    end)
    
    -- Restore cursor speed when Shift+F13 is received (Kanata release hook)
    hl.bind(mod .. "SHIFT + F13", function()
        hl.config({ input = { sensitivity = 0 } })
    end)
end

-- Playerctl Commands (F15 and mods)
hl.bind("F15", hl.dsp.exec_cmd("playerctl position 10+"))
hl.bind("SHIFT + F15", hl.dsp.exec_cmd("playerctl position 30+"))

-- Main Monitor Helpers (open special workspaces & Caelestia panels on main monitor regardless of focus)
-- Pick monitor at x == 0 with lowest y (excluding HYPRSCREEN), falling back to lowest-y non-HYPRSCREEN active monitor.
local function get_main_monitor()
    local best_x0, best_any
    for _, m in ipairs(hl.get_monitors()) do
        if m.name ~= "HYPRSCREEN" and not m.disabled then
            if m.x == 0 and (not best_x0 or m.y < best_x0.y) then
                best_x0 = m
            end
            if not best_any or m.y < best_any.y then
                best_any = m
            end
        end
    end
    return best_x0 or best_any
end

local function focus_main_monitor()
    local main = get_main_monitor()
    if not main then return false end

    local cur = hl.get_active_monitor()
    if cur and cur.name == main.name then
        return false
    end

    local prev_no_warps = hl.get_config("cursor:no_warps") == true
    hl.config({ cursor = { no_warps = true } })
    hl.dispatch(hl.dsp.focus({ monitor = main.name }))
    hl.config({ cursor = { no_warps = prev_no_warps } })
    return true
end

local function toggle_special_on_main(ws)
    return function()
        focus_main_monitor()
        hl.dispatch(hl.dsp.exec_cmd("caelestia toggle " .. ws))
    end
end

-- Quickshell updates Hypr.focusedMonitor asynchronously from Hyprland's focusedmon event;
-- delay briefly only when focus moved so ShellState.forActive() resolves the main monitor.
local function exec_on_main(cmd, immediate_fn)
    return function()
        if focus_main_monitor() then
            hl.dispatch(hl.dsp.exec_cmd("sleep 0.05 && " .. cmd))
        elseif immediate_fn then
            immediate_fn()
        else
            hl.dispatch(hl.dsp.exec_cmd(cmd))
        end
    end
end

-- Caelestia Drawers & Panels
hl.unbind("SUPER + SUPER_L")
hl.bind("SUPER + SUPER_L", exec_on_main("caelestia shell drawers toggle launcher"), { release = true })
hl.unbind(vars.kbSession)
hl.bind(vars.kbSession, exec_on_main("caelestia shell drawers toggle session"))
hl.unbind(vars.kbShowSidebar)
hl.bind(vars.kbShowSidebar, exec_on_main("caelestia shell drawers toggle sidebar"))
hl.unbind(vars.kbShowPanels)
hl.bind(vars.kbShowPanels, exec_on_main(
    "hyprctl eval \"hl.dispatch(hl.dsp.global('caelestia:showall'))\"",
    function() hl.dispatch(hl.dsp.global("caelestia:showall")) end
))

-- Terminals
hl.unbind("SUPER + T")
hl.bind("SUPER + T", hl.dsp.exec_cmd("~/.config/caelestia/scripts/hyprfocus.sh --client \"kitty\" --launcher \"kitty\""))
hl.bind(launchHere .. " + T", hl.dsp.exec_cmd("app2unit -- kitty"))

hl.unbind("PAUSE")
hl.bind("PAUSE", toggle_special_on_main("terminal"))

-- Game Engines
hl.unbind("SUPER + G")
hl.bind("SUPER + G", hl.dsp.exec_cmd("~/.config/caelestia/scripts/hyprfocus.sh --client \"Godot\" --launcher \"godot\""))
hl.bind(launchHere .. " + G", hl.dsp.exec_cmd("app2unit -- godot"), { release = true })

-- Code Editors
hl.unbind("SUPER + C")
hl.unbind(launchHere .. " + C")
hl.bind("SUPER + C", hl.dsp.exec_cmd("~/.config/caelestia/scripts/hyprfocus.sh --client \"" .. vars.editor .. "\" --launcher \"" .. vars.editor .. "\""))
hl.bind(launchHere .. " + C", hl.dsp.exec_cmd("app2unit -- " .. vars.editor), { release = true })

-- Web Browsers
hl.unbind("SUPER + W")
hl.bind("SUPER + W", hl.dsp.exec_cmd("~/.config/caelestia/scripts/hyprfocus.sh --client \"zen\" --launcher \"zen-browser\""))
hl.bind(launchHere .. " + W", hl.dsp.exec_cmd("app2unit -- zen-browser"), { release = true })
hl.bind(variant .. " + W", hl.dsp.exec_cmd("~/.config/caelestia/scripts/hyprfocus.sh --client \"vivaldi-stable\" --launcher \"vivaldi\""))
hl.bind(variantLaunchHere .. " + W", hl.dsp.exec_cmd("app2unit -- vivaldi"), { release = true })

-- Audio Apps
hl.unbind("SUPER + A")
hl.bind("SUPER + A", toggle_special_on_main("audio"), { release = true })

-- Communication Apps
hl.unbind("SUPER + M")
hl.bind("SUPER + M", toggle_special_on_main("communication"), { release = true })
hl.unbind("SUPER + E")
hl.bind("SUPER + E", hl.dsp.exec_cmd("~/.config/caelestia/scripts/hyprfocus.sh --client \"thunderbird\" --launcher \"thunderbird\""))

-- Notetaking Apps
hl.unbind("SUPER + O")
hl.bind("SUPER + O", hl.dsp.exec_cmd("~/.config/caelestia/scripts/hyprfocus.sh --client \"md.obsidian.Obsidian\" --launcher \"obsidian\""), { release = true })
hl.bind(launchHere .. " + O", hl.dsp.exec_cmd("app2unit -- obsidian"), { release = true })
hl.bind(variant .. " + O", hl.dsp.exec_cmd("'~/.config/caelestia/scripts/hyprfocus.sh --client \"md.obsidian.Obsidian\" --launcher \"obsidian\""))
hl.bind(variantLaunchHere .. " + O", hl.dsp.exec_cmd("app2unit -- obsidian"), { release = true })

-- Todo Apps
hl.unbind("SUPER + S")
hl.bind("SUPER + S", toggle_special_on_main("todo"), { release = true })

-- Writing Apps
hl.unbind("SUPER + P")
hl.bind("SUPER + P", hl.dsp.exec_cmd(
    [[fish -c '~/.config/caelestia/scripts/hyprfocus.sh --client "steam_proton" --launcher "~/.wine/drive_c/Program\ Files/Aeon\ Timeline/AeonTimeline.exe"']]
), { release = true })

-- CyberSecurity
hl.unbind("SUPER + B")
hl.bind("SUPER + B", hl.dsp.exec_cmd('~/.config/caelestia/scripts/hyprfocus.sh --client \"burp-StartBurp\" --launcher \"burpsuite\"'))
hl.bind(launchHere .. " + B", hl.dsp.exec_cmd("app2unit -- burpsuite"), { release = true })
hl.bind(variant .. " + B", hl.dsp.exec_cmd('~/.config/caelestia/scripts/hyprfocus.sh --client \"chromium-browser\"'))

-- AI
hl.unbind("SUPER + R")
hl.bind("SUPER + R", hl.dsp.exec_cmd('~/.config/caelestia/scripts/hyprfocus.sh --client \"antigravity\" --launcher \"antigravity\"'))

-- EBooks
hl.unbind("SUPER + L")
hl.bind("SUPER + L", hl.dsp.exec_cmd('~/.config/caelestia/scripts/hyprfocus.sh --client \"calibre\" --launcher \"calibre\"'))
hl.bind(launchHere .. " + L", hl.dsp.exec_cmd("app2unit -- calibre"), { release = true })

-- Discworld
hl.unbind("SUPER + D")
hl.bind("SUPER + D", hl.dsp.exec_cmd(
    '~/.config/caelestia/scripts/hyprfocus.sh --client "discworld" --launcher "kitty --class discworld -e blightmud -c discworld.starturtle.net:4242"'
), { release = true })
hl.bind(launchHere .. " + D", hl.dsp.exec_cmd("app2unit -- 'Discworld MUD'"), { release = true })
hl.bind(variant .. " + D", hl.dsp.exec_cmd(
    '~/.config/caelestia/scripts/hyprfocus.sh --client "clone" --launcher "kitty -e --class clone blightmud -c discworld.starturtle.net:4242"'
), { release = true })
hl.unbind("SUPER + F")
hl.bind("SUPER + F", toggle_special_on_main("ftp"), { release = true })

-- System Monitor special workspace (override base hyprland/keybinds.lua)
hl.unbind(vars.kbSystemMonitorWs)
hl.bind(vars.kbSystemMonitorWs, toggle_special_on_main("sysmon"))

-- ── Safe close (double Super+Q to close) ────────────────────────────────────
local safe_close_script = os.getenv("HOME") .. "/.config/caelestia/scripts/safe-close.sh"
local safe_close_state  = "/tmp/hypr-safe-close-state"

-- Register window rule for safe_close_pending tag using configured warning color
hl.window_rule({
    name         = "safe_close_pending_rule",
    match        = { tag = "safe_close_pending" },
    border_color = vars.closingWindowBorderColour or "rgba(e67e80ee)",
})

hl.unbind("SUPER + Q")
hl.bind("SUPER + Q", hl.dsp.exec_cmd("bash " .. safe_close_script), { release = true })

-- Reset when focus moves away from pending window
hl.on("window.active", function(_win)
    local f = io.open(safe_close_state, "r")
    if not f then return end

    local line = f:read("*l")
    f:close()

    local pending_addr = line and line:match("^([^|]+)")
    if not pending_addr then return end

    local active = hl.get_active_window()
    local current_addr = active and tostring(active.address) or ""

    if current_addr ~= pending_addr then
        hl.exec_cmd("bash " .. safe_close_script .. " --reset")
    end
end)
