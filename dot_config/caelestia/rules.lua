-- User window, workspace, and layer rules

-----------------------------
---- HyprDark Window Plugin ----
-----------------------------

local home = os.getenv("HOME")
local darkwindow_so = home .. "/.local/share/hypr-darkwindow/out/hypr-darkwindow.so"
local darkwindow_file = io.open(darkwindow_so, "r")
if darkwindow_file then
    darkwindow_file:close()
    -- Must be called unconditionally on every reload so Hyprland doesn't unload it and re-reload in a loop
    hl.plugin.load(darkwindow_so)
end

if hl.plugin.darkwindow ~= nil then
    hl.config({
        plugin = {
            darkwindow = {
                load_shaders = "",
            },
        },
    })

    hl.plugin.darkwindow.load_shader("everforest_unfocused", {
        path = home .. "/.config/caelestia/shaders/everforest_unfocused.glsl",
        args = {
            targetOpacity = 0.80,
            bgMaxLuma     = 0.32,
            fgMinLuma     = 0.54,
            chromaMin     = 0.08,
            chromaMax     = 0.22,
        },
        introduces_transparency = true,
        fade_in_speed           = 1.5,
        fade_out_speed          = 1.5,
    })
end

--------------------------
---- Workspace Rules -----
--------------------------


-- External Monitors
hl.workspace_rule( { workspace = "m[DP-1]", gaps_out = 8, gaps_in = 8 } )

hl.workspace_rule( {
	workspace 	= "name:hyprscreen",
	monitor   	= "HYPRSCREEN",
	gaps_out 	= 0,
	gaps_in 	= 0,
	default 	= true,
	persistent  = false,
	no_shadow	= true,
	layout 		= "dwindle",
} )

-- Special Workspaces (spawn default app when created empty)
local special_programs = {
    [ "special:terminal" ]      = "kitty --class dropdown-terminal",
    [ "special:audio" ]         = "spotify-launcher --skip-update",
    [ "special:ftp" ]           = "kitty --class termscp -e termscp",
    [ "special:communication" ] = "kitty --class nchat -e nchat",
    [ "special:todo" ]          = "superproductivity",
}

hl.on( "workspace.created", function( ws )
    if ws.is_empty then
        local cmd = special_programs[ ws.name ]
        if cmd then
            hl.exec_cmd( "[workspace " .. ws.name .. "] " .. cmd )
        end
    end
end )

--------------------------
---- Window Rules --------
--------------------------

-- Default 
hl.window_rule( {
    match            = { class = "(.*)" },
    opacity          = 1.0,
    persistent_size  = false,
    center           = false,
} )


-- Unfocused windows: semi-transparent Everforest Dark Hard backgrounds, opaque foreground/accents along an S-curve
if hl.plugin.darkwindow ~= nil then
    hl.window_rule( {
        name  = "everforest-unfocused-shader",
        match = { focus = false },
        ["darkwindow:shade"] = "everforest_unfocused",
    } )
end

-- Fullscreen visual overrides (placed after unfocused shader rule so fullscreen stays unshaded)
local fullscreen_rule = { match = { fullscreen = true }, no_shadow = true, opaque = true }
if hl.plugin.darkwindow ~= nil then fullscreen_rule["darkwindow:shade"] = "" end
hl.window_rule( fullscreen_rule )

-- Video Players (keep unshaded even when unfocused)
local video_class_rule = { match = { class = "vlc|Plex|mpv" }, opacity = "1.0 override", no_dim = true }
local video_title_rule = {
	match = { title = ".*YouTube.*|.*Udemy.*|Picture-in-Picture" },
	opacity = "1.0 override",
	no_dim = true,
}
if hl.plugin.darkwindow ~= nil then
    video_class_rule["darkwindow:shade"] = ""
    video_title_rule["darkwindow:shade"] = ""
end
hl.window_rule( video_class_rule )
hl.window_rule( video_title_rule )

-- Game Engines
hl.window_rule( { match = { initial_title = "Godot" }, tile = true } )

-- Code Editors
hl.window_rule( { match = { class = "codium" }, min_size = "800 monitor_h*1" } )

-- Dropdown Terminal
hl.window_rule( {
    match     = { class = "dropdown-terminal" },
    workspace = "special:terminal",
    float     = true,
    center    = true,
    size      = "1200 monitor_h*0.8",
} )

-- FTP
hl.window_rule( {
    match     = { class = "termscp" },
    workspace = "special:ftp",
    float     = true,
    center    = true,
    size      = "1780 monitor_h*0.8",
} )

-- Sysmon
hl.window_rule( {
    match  = { class = "btop" },
    float  = true,
    center = true,
    size   = "1780 1000",
} )

-- Communication
hl.window_rule( {
    name      = "special-communication-layout-rules",
    match     = { class = "nchat|vesktop" },
    workspace = "special:communication",
    pseudo    = true,
    size      = "monitor_w*0.8 monitor_h*0.8",
} )

-- Audio
hl.window_rule( {
    name      = "special-music-layout-rules",
    match     = { class = "Spotify|Plexamp|dev.aunetx.deezer|pocket-casts" },
    workspace = "special:audio",
    pseudo    = true,
    size      = "monitor_w*0.5 monitor_h*0.8",
} )

hl.window_rule( {
   name      = "spotify-wayland-layout-rules",
   match     = { initial_title = "Spotify( Free)?" },
   workspace = "special:audio",
   pseudo    = true,
} )

-- Notes
hl.window_rule( {
    name      = "special-todo-layout-rules",
    match     = { class = "superproductivity" },
    workspace = "special:todo",
    float     = true,
    center    = true,
    size      = "1780 monitor_h*0.9",
} )
