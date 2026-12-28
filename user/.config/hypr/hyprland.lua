-- ─────────────────────────────────────────────────
-- Hyprland Configuration — archcore
-- RTX 5070 (DP-5, 3440x1440) + AMD iGPU (DP-3, 3840x2160)
-- ─────────────────────────────────────────────────
--
-- File layout:
-- - monitors: physical display arrangement and refresh rates
-- - environment: Wayland / NVIDIA compatibility knobs
-- - look and feel: gaps, opacity, blur, animation
-- - keybindings: app launch, workspace movement, screenshots, media keys
-- - window/workspace rules: force specific apps onto specific monitors/workspaces

-- The portrait display scans out on AMD while NVIDIA renders the desktop.
-- Use implicit synchronization for cross-GPU buffers after DPMS wake.
-- Aquamarine caches this setting; log out/in after first applying it.
hl.env("AQ_MGPU_NO_EXPLICIT", "1")
hl.env("AQ_FORCE_LINEAR_BLIT", "0")

--###############
--## MONITORS ###
--###############

-- Ultrawide main display.
-- Coordinates start at 0x0 because every other monitor is positioned relative to this one.
hl.monitor({ ["output"] = "DP-5", ["mode"] = "3440x1440@159.96", ["position"] = "0x0", ["scale"] = 1.0 })

-- Vertical 4K side monitor.
-- `transform, 3` means rotate 270 degrees.
-- Use exact 5/3 scale so the rotated logical size is exactly 1296x2304.
-- x=-1296 is Hyprland's auto-left placement: adjacent with no gap or overlap.
hl.monitor({ ["output"] = "DP-3", ["mode"] = "3840x2160@60", ["position"] = "-1296x0", ["scale"] = 1.666667, ["transform"] = 3, ["vrr"] = 0, ["bitdepth"] = 8, ["cm"] = "srgb" })

-- Fallback for any other/hotplugged monitor
hl.monitor({ ["output"] = "", ["mode"] = "preferred", ["position"] = "auto", ["scale"] = 1 })

-- hyprmoncfg writes the active monitor profile here.
-- Keep the static monitor lines above as a fallback; this sourced file can override them
-- when a saved profile or the daemon applies a layout.
--##################
--## MY PROGRAMS ###
--##################

hl.layer_rule({ ["name"] = "migrated-5", ["blur"] = true, ["match"] = { ["namespace"] = "hyprlock" } })
hl.layer_rule({ ["name"] = "migrated-6", ["ignore_alpha"] = 0, ["match"] = { ["namespace"] = "hyprlock" } })

-- Stillwater: blur visible glass, not transparent hit targets.
hl.layer_rule({
    name = "stillwater-desktop-glass",
    match = { namespace = "^(swaync-(notification-window|control-center)|tensor-notification-details|tensor-eww-glass|tensor-glass-bar|tensor-power-menu|swayosd)$" },
    blur = true,
    ignore_alpha = 0.08,
})

--############################
--## ENVIRONMENT VARIABLES ###
--############################

-- NVIDIA-on-Wayland compatibility flags.
-- These make Electron/VA-API/GBM and GL stacks choose the discrete NVIDIA path consistently.
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
hl.env("GBM_BACKEND", "nvidia-drm")
hl.env("NVD_BACKEND", "direct")

-- Toolkit/session hints.
-- These tell GTK/Qt/Mozilla/Electron to prefer native Wayland where possible.
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct:qt5ct")
hl.env("QT_STYLE_OVERRIDE", "Fusion")
hl.env("GTK_THEME", "Adwaita:dark")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Cursor theme shared by both XWayland and native Hyprland cursor handling.
hl.env("XCURSOR_THEME", "macOS")
hl.env("HYPRCURSOR_THEME", "macOS")
hl.env("XCURSOR_SIZE", "18")
hl.env("HYPRCURSOR_SIZE", "18")

hl.config({ ["cursor"] = { ["no_hardware_cursors"] = true } })

--################
--## AUTOSTART ###
--################

-- Session startup itself is centralized in `scripts/session-start.sh`.
-- Keep most launch ordering there instead of stacking many `exec-once` lines in this file.
-- exec-once = hyprctl output create headless SUNSHINE (disabled - causes race condition with Sunshine)
-- Notification daemon (swaync replaces dunst)
-- exec-once = nm-applet --indicator  # disabled — no tray icon needed
-- Clipboard: cliphist (persistent, with large item limit to handle ~1GB history)
-- EWW widget daemon
-- Focus tracking daemon (digital well-being)
-- TUI Dashboard on secondary display (delayed to let other apps settle)

--####################
--## LOOK AND FEEL ###
--####################

-- Inner/outer gaps are the spaces between windows and between windows + screen edges.
-- Keep side-by-side tiled windows just a touch tighter without collapsing the layout.
hl.config({ ["general"] = { ["gaps_in"] = 2 } })
hl.config({ ["general"] = { ["gaps_out"] = 4 } })

-- Border size and colors define focused vs unfocused window outlines.
hl.config({ ["general"] = { ["border_size"] = 1 } })
hl.config({ ["general"] = { ["col"] = { ["active_border"] = { colors = {"rgba(a8d8d2b0)", "rgba(d8f1ec66)"}, angle = 45 } } } })
hl.config({ ["general"] = { ["col"] = { ["inactive_border"] = "rgba(c2ccd32b)" } } })
hl.config({ ["general"] = { ["resize_on_border"] = true } })
hl.config({ ["general"] = { ["allow_tearing"] = false } })

-- `dwindle` is the tiling algorithm currently used for normal windows.
hl.config({ ["general"] = { ["layout"] = "dwindle" } })

-- Opacity only affects non-fullscreen windows. Fullscreen remains fully opaque.
hl.config({ ["decoration"] = { ["rounding"] = 18 } })
hl.config({ ["decoration"] = { ["rounding_power"] = 2 } })
-- Let surfaces provide transparency; preserve application text.
hl.config({ ["decoration"] = { ["active_opacity"] = 1.0 } })
hl.config({ ["decoration"] = { ["inactive_opacity"] = 0.97 } })
hl.config({ ["decoration"] = { ["fullscreen_opacity"] = 1.0 } })

-- Shadow is intentionally subtle because blur/opacities already provide depth.
hl.config({ ["decoration"] = { ["shadow"] = { ["enabled"] = true } } })
hl.config({ ["decoration"] = { ["shadow"] = { ["range"] = 8 } } })
hl.config({ ["decoration"] = { ["shadow"] = { ["render_power"] = 3 } } })
hl.config({ ["decoration"] = { ["shadow"] = { ["color"] = "rgba(1a1a1aee)" } } })

-- Blur strength controls the "frosted glass" effect on translucent windows/layers.
hl.config({ ["decoration"] = { ["blur"] = { ["enabled"] = true } } })
-- Native fallback only: nearest integral radius to 92% of ten. Lens presets already adjusted.
hl.config({ ["decoration"] = { ["blur"] = { ["size"] = 9 } } })
hl.config({ ["decoration"] = { ["blur"] = { ["passes"] = 2 } } })
hl.config({ ["decoration"] = { ["blur"] = { ["new_optimizations"] = true } } })
hl.config({ ["decoration"] = { ["blur"] = { ["vibrancy"] = 0.25 } } })
-- Native acrylic; no output capture by the bar.
hl.config({ decoration = { blur = { variant = "acrylic", popups = true, acrylic = {
    refraction = 24, bulb = 48, clarity = 0.82, aberration = 0.025, tint = "rgba(a8d8d210)"
} } } })

-- One optical pass per visible surface. Keep native acrylic available without the plugin.
do
    local dir = os.getenv("HOME") .. "/.local/lib/stillwater/"
    local path = dir .. "hyprglass-1.3.0-hyprland-0.57.2-menu1.so"
    local file = io.open(path, "rb")
    if not file then
        path = dir .. "hyprglass-1.3.0-hyprland-0.57.2.so"
        file = io.open(path, "rb")
    end
    if file then
        file:close()
        hl.plugin.load(path)
    end
    local hg = hl.plugin.hyprglass
    if hg then
        hg.config({
            enabled = false, default_theme = "dark",
            layers = { enabled = true, manage_blur = true, live_resample = true, live_resample_fps = 30 },
        })
        local function material(name, width, height, blur, reflection)
            hg.preset(name, {
                edge_thickness_px = width, edge_height = height, fresnel_reflection = reflection,
                refraction_strength = 0.88, chromatic_aberration = 0.18,
                specular_strength = 0.58, specular_angle = 325, fresnel_strength = 0.42,
                fresnel_tint = 0.52, blur_strength = blur, glass_opacity = 1.0,
                tint_color = 0x9ed9ef0c, brightness = 1.04, contrast = 1.03, saturation = 1.22,
                adaptive_mode = "local", adaptive_contrast = 4.5, adaptive_color = 0x0e1620ff,
                adaptive_spread = 90, adaptive_ceiling = 0.68, xray = false,
            })
        end
        material("capsule", 9, 18, 0.36, 0.64)
        material("stillwater_menu", 9, 18, 0.36, 0.64)
        material("card", 15, 30, 0.53, 0.60)
        material("sheet", 20, 36, 0.77, 0.54)
        hg.layer("tensor-glass-bar", { preset = "capsule", mask_mode = "alpha", shape = { radius = 18 },
            popups = { enabled = true, preset = "card", mask_mode = "contour", mask_threshold = 0.10 } })
        local function outline(namespace, preset)
            hg.layer(namespace, { preset = preset, mask_mode = "contour", mask_threshold = 0.12 })
        end
        outline("swaync-notification-window", "card")
        outline("swaync-control-center", "card")
        outline("tensor-notification-details", "card")
        outline("tensor-eww-glass", "card")
        outline("tensor-power-menu", "card")
        hg.layer("walker", { preset = "sheet", mask_mode = "alpha", shape = { radius = 22 } })
        outline("swayosd", "capsule")
        local apps = [=[^(com\.mitchellh\.ghostty|zen|thunar|Thunar|org\.kde\.dolphin)$]=]
        hl.window_rule({ name = "stillwater-lens", match = { class = apps, fullscreen = false }, tag = "+hyprglass_enabled" })
        hl.window_rule({ name = "stillwater-depth", match = { class = apps, fullscreen = false }, tag = "+hyprglass_preset_sheet" })
    end
end

hl.config({ ["animations"] = { ["enabled"] = true } })

hl.curve("easeOutQuart", { type = "bezier", points = { {0.25, 1}, {0.5, 1} } })
hl.curve("easeOutCubic", { type = "bezier", points = { {0.33, 1}, {0.68, 1} } })
hl.curve("easeInCubic", { type = "bezier", points = { {0.32, 0}, {0.67, 0} } })
hl.curve("smooth", { type = "bezier", points = { {0.22, 1}, {0.36, 1} } })
hl.curve("gentleOvershot", { type = "bezier", points = { {0.16, 1}, {0.3, 1.08} } })

hl.animation({ ["leaf"] = "global", ["enabled"] = true, ["speed"] = 1, ["bezier"] = "default" })

hl.animation({ ["leaf"] = "border", ["enabled"] = true, ["speed"] = 1.9, ["bezier"] = "easeOutQuart" })
hl.animation({ ["leaf"] = "windows", ["enabled"] = true, ["speed"] = 2.6, ["bezier"] = "smooth" })
hl.animation({ ["leaf"] = "windowsIn", ["enabled"] = true, ["speed"] = 2.6, ["bezier"] = "smooth", ["style"] = "popin 95%" })
hl.animation({ ["leaf"] = "windowsOut", ["enabled"] = true, ["speed"] = 1.9, ["bezier"] = "easeInCubic", ["style"] = "popin 95%" })

hl.animation({ ["leaf"] = "fadeIn", ["enabled"] = true, ["speed"] = 1.9, ["bezier"] = "easeOutCubic" })
hl.animation({ ["leaf"] = "fadeOut", ["enabled"] = true, ["speed"] = 1.4, ["bezier"] = "easeInCubic" })
hl.animation({ ["leaf"] = "fade", ["enabled"] = true, ["speed"] = 1.9, ["bezier"] = "easeOutCubic" })

hl.animation({ ["leaf"] = "layers", ["enabled"] = true, ["speed"] = 1.9, ["bezier"] = "smooth" })
hl.animation({ ["leaf"] = "layersIn", ["enabled"] = true, ["speed"] = 1.9, ["bezier"] = "smooth", ["style"] = "fade" })
hl.animation({ ["leaf"] = "layersOut", ["enabled"] = true, ["speed"] = 1.4, ["bezier"] = "easeInCubic", ["style"] = "fade" })

hl.animation({ ["leaf"] = "fadeLayersIn", ["enabled"] = true, ["speed"] = 1.9, ["bezier"] = "easeOutCubic" })
hl.animation({ ["leaf"] = "fadeLayersOut", ["enabled"] = true, ["speed"] = 1.4, ["bezier"] = "easeInCubic" })

local function workspace_motion(enabled)
    hl.animation({ ["leaf"] = "workspaces", ["enabled"] = enabled, ["speed"] = 2.6, ["bezier"] = "smooth", ["style"] = "slide" })
end
workspace_motion(true)

-- Hyprland 0.55 removed the old dwindle:pseudotile config key.
-- Keep pseudo control on the keybind instead: Command+P still uses the `pseudo` dispatcher.
hl.config({ ["dwindle"] = { ["preserve_split"] = true } })

hl.config({ ["master"] = { ["new_status"] = "master" } })

-- Disable stock Hyprland branding/wallpaper so the session looks custom instead of default.
hl.config({ ["misc"] = {
    ["force_default_wallpaper"] = 0,
    ["disable_hyprland_logo"] = true,
    ["disable_splash_rendering"] = true,
    ["background_color"] = "0x000000",
} })
hl.config({ ["misc"] = { ["disable_hyprland_logo"] = true } })

-- explicit_sync = 1

-- Hyprland 0.55 moved VFR from misc:vfr to debug:vfr.
hl.config({ ["debug"] = { ["vfr"] = true } })

--############
--## INPUT ###
--############

-- Dual keyboard layout without a modifier-only layout toggle.
hl.config({ ["input"] = { ["kb_layout"] = "us,ru" } })
hl.config({ ["input"] = { ["kb_options"] = "altwin:swap_alt_win" } })
hl.config({ ["input"] = { ["follow_mouse"] = 1 } })
hl.config({ ["input"] = { ["sensitivity"] = 0 } })
-- Distinguish a wheel click from a wheel drag on a window.
hl.config({ binds = { drag_threshold = 10 } })
-- Keep the frame on its own output after a move or resize. Hyprland's
-- onscreen policy moves a box but does not shrink an oversized one.
-- The two Stillwater strips each reserve 8 + 50 logical px. Leave 5 px
-- per edge (4 px gap + 1 px border). Re-evaluate on workspace transfers.
hl.config({ misc = { new_float_force_onscreen = 2, float_force_onscreen = 2 } })
hl.window_rule({ name = "stillwater-float-bounds",
    match = { float = true, fullscreen = false, class = ".+", workspace = "r[1-9999]" },
    max_size = "monitor_w-10 monitor_h-68" })

-- Hyprland 0.57's explicit resize dispatcher bypasses max_size and has no
-- geometry-change Lua event. Inspect only active desktop floats; no IPC or
-- capture. Native drag release handles position, so never fight a normal drag.
do
    local function fit(w, m)
        if not w.mapped or w.hidden or not w.floating or w.fullscreen ~= 0 or
           not w.class or w.class == "" or (w.class == "steam_app_431960" and w.title == "") then return end
        local width, height = m.width, m.height
        if m.transform % 2 == 1 then width, height = height, width end
        local r = m.reserved
        local limitX = math.floor(width / m.scale + 0.5) - r.left - r.right - 10
        local limitY = math.floor(height / m.scale + 0.5) - r.top - r.bottom - 10
        local size = w.size
        if limitX < 1 or limitY < 1 or (size.x <= limitX and size.y <= limitY) then return end
        hl.dispatch(hl.dsp.window.resize({ window = w, relative = false,
            x = math.min(size.x, limitX), y = math.min(size.y, limitY) }))
    end
    local function check_floats()
        for _, m in ipairs(hl.get_monitors()) do
            local ws = m.active_workspace
            if m.dpms_status and ws and type(ws.id) == "number" and ws.id > 0 then
                for _, w in ipairs(ws:get_windows()) do fit(w, m) end
            end
        end
    end
    -- Only arm from a real window event: registering at load or from
    -- config.reloaded crashed the 0.57.2 offline verifier in testing.
    local guard
    local function arm()
        if not guard then guard = hl.timer(check_floats, { timeout = 250, type = "repeat" }) end
    end
    hl.on("window.active", arm)
    hl.on("window.open", arm)
    hl.on("window.update_state", arm)
end

-- Hyprland's native floating-window edge and window snapping.
hl.config({ general = { snap = { enabled = true, monitor_gap = 18, window_gap = 12, respect_gaps = true } } })

hl.config({ ["input"] = { ["touchpad"] = { ["natural_scroll"] = false } } })

-- Bind every absolute tablet tool to the ultrawide. The vendor's saved
-- screen work area alone did not keep its virtual pen and eraser off DP-3.
-- The XP-Pen virtual mouse is relative input and has no tablet output mapping.
hl.device({ name = "ugtablet-deco-01-v3-pen", output = "DP-5" })
-- The v4 driver reports a larger ABS range than it emits in this XWayland
-- session. Measured maximum pen travel is about 119 x 58 mm at 200 units/mm.
hl.device({ name = "xp-pen-pen", output = "DP-5", active_area_size = { 119, 58.3 } })
hl.device({ name = "xp-pen-eraser", output = "DP-5", active_area_size = { 119, 58.3 } })
--##################
--## KEYBINDINGS ###
--##################

-- macOS Keyboard Layout Mapping:
-- - Control (Ctrl) → Ctrl (already standard)
-- - Option (Alt) → Alt
-- - Command (⌘) → Super key
-- All binds use $mainMod = SUPER for Command key behavior


-- Session-start script launches Wallpaper Engine, Quickshell, Hypridle, startup apps.

--######################
--## APPLICATION KEYS ###
--######################

-- Command+Space = App launcher (macOS Spotlight equivalent)
-- Desktop routing. Keep monitor-bound startup slots and special workspaces separate.
local function free_desktop()
    for id = 19, 999 do
        if not hl.get_workspace(tostring(id)) then return id end
    end
end

local function primary_walker()
    local m = hl.get_monitor("DP-5")
    if not m then return end
    hl.dispatch(hl.dsp.focus({ monitor = m.name }))
    -- Do not put a newly launched app behind or on top of a fullscreen game.
    if m.active_workspace and m.active_workspace.has_fullscreen then
        local target
        for _, ws in ipairs(hl.get_workspaces()) do
            if type(ws.id) == "number" and ws.id > 0 and ws.monitor and ws.monitor.name == m.name and not ws.has_fullscreen then
                target = math.min(target or ws.id, ws.id)
            end
        end
        target = target or free_desktop()
        if target then hl.dispatch(hl.dsp.focus({ workspace = tostring(target) })) end
    end
    hl.exec_cmd("walker")
end
hl.bind("SUPER + space", primary_walker)
hl.bind("F4", primary_walker)
hl.bind("XF86Search", primary_walker)

-- Native and keyboard fullscreen use the same reversible move. Maximize stays local.
do
    local homes = {}
    -- The window already animates its geometry. Do not also slide the desktop.
    local function transfer(w, id, follow)
        local move = hl.dsp.window.move({ window = w, workspace = tostring(id), follow = follow })
        workspace_motion(false)
        local ok, err = pcall(hl.dispatch, move)
        -- Keep the override through the first compositor frame.
        hl.timer(function() workspace_motion(true) end, { timeout = 40, type = "oneshot" })
        if not ok then error(err) end
    end
    local function reconcile(w)
        if not w or not w.mapped or not w.workspace or (w.workspace.id or 0) < 1 or w.pinned
            or w.class == "steam_app_431960" or not w.monitor then return end
        local key, ws = w.address, w.workspace
        local home = homes[key]
        if w.fullscreen == 2 then
            if home or not w.active then return end
            local id = free_desktop()
            if not id then return end
            homes[key] = { origin = ws.id, isolated = id, output = w.monitor.name }
            transfer(w, id, true)
        elseif home then
            homes[key] = nil
            local dest = hl.get_workspace(tostring(home.origin))
            if ws.id ~= home.isolated or w.monitor.name ~= home.output
                or (dest and (not dest.monitor or dest.monitor.name ~= home.output or dest.has_fullscreen)) then return end
            transfer(w, home.origin, w.active)
        end
    end
    local function check(w)
        if not w then return end
        local address = w.address
        hl.timer(function() reconcile(hl.get_window("address:" .. address)) end,
            { timeout = 60, type = "oneshot" })
    end
    hl.on("window.fullscreen", check)
    hl.on("window.open", check)
    hl.on("window.destroy", function(w) if w then homes[w.address] = nil end end)
end

-- Command+T = Open terminal (macOS convention)
hl.bind("SUPER + T", hl.dsp.exec_cmd("ghostty"))

-- Command+N = File manager (new window in macOS, but we'll use for file manager)
hl.on("hyprland.start", function()
    hl.exec_cmd("/home/iragonforce/.local/bin/dolphin-warm --preload")
end)

hl.bind("SUPER + N", hl.dsp.exec_cmd("dolphin-warm"))

-- Only these shortcuts wake standby. Super+L still locks while awake.
hl.config({ misc = { mouse_move_enables_dpms = false, key_press_enables_dpms = false } })
hl.bind("SUPER + L", hl.dsp.exec_cmd("~/.local/bin/standby-key super"), { locked = true, description = "Resume standby or lock" })
hl.bind("CTRL + L", hl.dsp.exec_cmd("~/.local/bin/standby-key ctrl"), { locked = true, non_consuming = true, description = "Resume standby or wake displays" })
-- Command+Shift+T = Theme switcher

--#########################
--## WINDOW MANAGEMENT  ###
--#########################

-- Command+Q = Kill focused app
hl.bind("SUPER + Q", hl.dsp.window.close())

-- Command+Shift+Q = Quit Hyprland (dangerous, like Command+Q quits apps in macOS)

-- Command+M = Minimize (Hyprland doesn't have native minimize, hide window instead)

-- One cycle for keyboard and wheel: floating -> fullscreen -> tiled -> floating.
do
    local pending
    local sizes = {}
    hl.on("window.destroy", function(w) if w then sizes[w.address] = nil end end)
    local function cycle_mode()
        pending = nil
        local w = hl.get_active_window()
        if not w or not w.mapped then return end
        if w.fullscreen == 2 then
            hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen" }))
            if w.floating then hl.dispatch(hl.dsp.window.float({ window = w, action = "disable" })) end
        elseif w.floating or w.fullscreen == 1 then
            if w.floating and w.fullscreen == 0 then
                sizes[w.address] = { x = w.size.x, y = w.size.y, output = w.monitor.name }
            end
            hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen" }))
        else
            hl.dispatch(hl.dsp.window.float({ window = w, action = "enable" }))
            local size = sizes[w.address]
            if size and size.output == w.monitor.name then
                hl.dispatch(hl.dsp.window.resize({ window = w, x = size.x, y = size.y, relative = false }))
                hl.dispatch(hl.dsp.window.center({ window = w }))
            end
        end
    end
    hl.bind("SUPER + F", cycle_mode)

    local function eligible(w)
        return w and w.mapped and w.class ~= "com.mitchellh.ghostty" and w.class ~= "Chatgpt"
    end
    local function wheel_click()
        local w, p = hl.get_active_window(), hl.get_cursor_pos()
        if not eligible(w) or not p or p.x < w.at.x or p.y < w.at.y
            or p.x >= w.at.x + w.size.x or p.y >= w.at.y + w.size.y then return end
        if pending and pending.address == w.address and math.abs(pending.x - p.x) <= 10
            and math.abs(pending.y - p.y) <= 10 then
            cycle_mode()
            return
        end
        local first = { address = w.address, x = p.x, y = p.y }
        pending = first
        hl.timer(function() if pending == first then pending = nil end end,
            { timeout = 360, type = "oneshot" })
    end
    local click = hl.bind("mouse:274", wheel_click, { click = true })
    local drag = hl.bind("mouse:274", hl.dsp.window.drag(), { mouse = true })
    local function sync_wheel()
        local w = hl.get_active_window()
        local enabled = eligible(w) or false
        click:set_enabled(enabled)
        drag:set_enabled(enabled and w.fullscreen == 0)
    end
    hl.on("window.active", sync_wheel)
    hl.on("window.class", sync_wheel)
    hl.on("window.fullscreen", sync_wheel)
    sync_wheel()
end

-- Command+Shift+F = Maximize within the usable area
hl.bind("SUPER + SHIFT + F", hl.dsp.window.fullscreen({ mode = "maximized" }))

-- Command+C/V/X use native Ghostty shortcuts in terminals and Ctrl+C/V/X in GUI apps.
local function clipboard_shortcut(key)
    return function()
        local window = hl.get_active_window()
        if not window then return end
        if window.class == "com.mitchellh.ghostty" then
            hl.dispatch(hl.dsp.pass({ window = "activewindow" }))
        else
            hl.dispatch(hl.dsp.send_shortcut({ mods = "CTRL", key = key, window = "activewindow" }))
        end
    end
end
hl.bind("SUPER + C", clipboard_shortcut("C"))
hl.bind("SUPER + V", clipboard_shortcut("V"))
hl.bind("SUPER + X", clipboard_shortcut("X"))

-- macOS-style text editing shortcuts
hl.bind("SUPER + left", hl.dsp.send_shortcut({ mods = "", key = "Home", window = "activewindow" }))
hl.bind("SUPER + right", hl.dsp.send_shortcut({ mods = "", key = "End", window = "activewindow" }))
hl.bind("SUPER + A", hl.dsp.send_shortcut({ mods = "CTRL", key = "A", window = "activewindow" }))
hl.bind("SUPER + Z", hl.dsp.send_shortcut({ mods = "CTRL", key = "Z", window = "activewindow" }))

-- macOS-style text selection
hl.bind("SUPER + SHIFT + left", hl.dsp.send_shortcut({ mods = "SHIFT", key = "Home", window = "activewindow" }))
hl.bind("SUPER + SHIFT + right", hl.dsp.send_shortcut({ mods = "SHIFT", key = "End", window = "activewindow" }))

-- Option-style word navigation and deletion
hl.bind("ALT + left", hl.dsp.send_shortcut({ mods = "CTRL", key = "Left", window = "activewindow" }))
hl.bind("ALT + right", hl.dsp.send_shortcut({ mods = "CTRL", key = "Right", window = "activewindow" }))
hl.bind("ALT + SHIFT + left", hl.dsp.send_shortcut({ mods = "CTRL + SHIFT", key = "Left", window = "activewindow" }))
hl.bind("ALT + SHIFT + right", hl.dsp.send_shortcut({ mods = "CTRL + SHIFT", key = "Right", window = "activewindow" }))
hl.bind("ALT + Backspace", hl.dsp.send_shortcut({ mods = "CTRL", key = "BackSpace", window = "activewindow" }))

-- Redo and close focused window
hl.bind("SUPER + SHIFT + Z", hl.dsp.send_shortcut({ mods = "CTRL + SHIFT", key = "Z", window = "activewindow" }))
hl.bind("SUPER + W", hl.dsp.window.close())



-- Keep floating toggle on Command+Option+V.
hl.bind("SUPER + ALT + V", hl.dsp.window.float({ action = "toggle" }))


--#########################
--## FOCUS NAVIGATION   ###
--#########################

-- Arrow keys for focus navigation

-- Vim keys (hjkl) for focus navigation
hl.bind("SUPER + k", hl.dsp.focus({ direction = "up" }))

--#########################
--## WINDOW MOVEMENT    ###
--#########################

-- Command+Shift+Arrow = Move window
hl.bind("SUPER + ALT + SHIFT + left", hl.dsp.window.move({ direction = "left" }))
hl.bind("SUPER + ALT + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
hl.bind("SUPER + ALT + SHIFT + up", hl.dsp.window.move({ direction = "up" }))
hl.bind("SUPER + ALT + SHIFT + down", hl.dsp.window.move({ direction = "down" }))

-- Command+Shift+hjkl = Move window (vim style)

--#########################
--## WINDOW RESIZING    ###
--#########################

-- Control+Command+Arrow = Resize window

--#########################
--## WORKSPACE KEYS     ###
--#########################

-- Same slot permutation as WorkspaceApps.desktopSlots. Read only the
-- bounded flat ID array written atomically on drop, never executable Lua.
local function desktop_slots(m)
    local first = m.name == "DP-3" and 10 or 1
    local slots, live, saved, seen = {}, {}, {}, {}
    for id = first, first + 8 do table.insert(slots, id) end
    for _, ws in ipairs(hl.get_workspaces()) do
        if type(ws.id) == "number" and ws.id > 0 and ws.monitor and ws.monitor.name == m.name then
            live[ws.id] = true
            if ws.id >= 19 then table.insert(slots, ws.id) end
        end
    end
    table.sort(slots)
    local f = io.open(os.getenv("HOME") .. "/.local/state/quickshell/workspace-order.json", "r")
    if f then
        local data = f:read(16385) or ""
        f:close()
        if #data <= 16384 and data:match('^%s*%[[%s,"%d]*%]%s*$') then
            for digits in data:gmatch("%d+") do
                local id = tonumber(digits)
                if id and not seen[id] then
                    seen[id] = true
                    table.insert(saved, id)
                end
            end
        end
    end
    local complete = true
    for id = first, first + 8 do complete = complete and seen[id] end
    local rank = {}
    for index, id in ipairs(saved) do rank[id] = index end
    local ordered = {}
    for _, id in ipairs(slots) do
        if complete or live[id] then table.insert(ordered, id) end
    end
    table.sort(ordered, function(a, b)
        return (rank[a] or (#saved + a)) < (rank[b] or (#saved + b))
    end)
    local next_slot = 1
    for i, id in ipairs(slots) do
        if complete or live[id] then
            slots[i] = ordered[next_slot]
            next_slot = next_slot + 1
        end
    end
    return slots, live
end

local function desktop_key(slot, move)
    local m = hl.get_monitor_at_cursor() or hl.get_active_monitor()
    if not m or (m.name ~= "DP-3" and m.name ~= "DP-5") then return end
    local slots = desktop_slots(m)
    local target = tostring(slots[slot])
    if move then
        local w = hl.get_active_window()
        if w and w.mapped and not w.pinned then
            hl.dispatch(hl.dsp.window.move({ window = w, workspace = target, follow = true }))
        end
    else
        hl.dispatch(hl.dsp.focus({ monitor = m.name }))
        hl.dispatch(hl.dsp.focus({ workspace = target }))
    end
end
for slot = 1, 9 do
    hl.bind("SUPER + " .. slot, function() desktop_key(slot, false) end)
    hl.bind("SUPER + SHIFT + " .. slot, function() desktop_key(slot, true) end)
end

-- Cycle existing normal workspaces only on the output under the pointer.
local function cycle_desktop(step)
    local m = hl.get_monitor_at_cursor() or hl.get_active_monitor()
    if not m or not m.active_workspace then return end
    local slots, live = desktop_slots(m)
    local ids = {}
    for _, id in ipairs(slots) do
        if live[id] then table.insert(ids, id) end
    end
    for i, id in ipairs(ids) do
        if id == m.active_workspace.id and #ids > 1 then
            local target = ids[(i - 1 + step) % #ids + 1]
            hl.dispatch(hl.dsp.focus({ monitor = m.name }))
            hl.dispatch(hl.dsp.focus({ workspace = tostring(target) }))
            return
        end
    end
end
hl.bind("SUPER + Tab", function() cycle_desktop(1) end)
hl.bind("SUPER + SHIFT + Tab", function() cycle_desktop(-1) end)
--#########################
--## SCREENSHOT & PASTE ###
--#########################

-- Print = Omasnap region capture (saves PNG and copies image to clipboard).
-- Omasnap output: ~/.config/omasnap/omasnap.conf (autosave into ~/screenshots).
hl.bind("Print", hl.dsp.exec_cmd("bash -lc '$HOME/.local/bin/omasnap --capture-region'"))

-- BEGIN desktop-config modifier chords
-- Order-independent modifier-only launchers.
-- XKB keycodes support left and right modifiers.
-- No ordinary keystrokes are recorded or logged.
do
    local modifier = {
        [37] = "ctrl",  [105] = "ctrl",
        [64] = "alt",   [108] = "alt",
        [133] = "super", [134] = "super",
    }

    local pressed = {}
    local chord_active = false
    local used_other_key = false
    local launched = false

    local function held(kind)
        for key, role in pairs(modifier) do
            if role == kind and pressed[key] then
                return true
            end
        end
        return false
    end

    local function any_modifier_held()
        return held("ctrl") or held("alt") or held("super")
    end

    local function other_key_held()
        for key in pairs(pressed) do
            if not modifier[key] then
                return true
            end
        end
        return false
    end

    -- Minimize into a hidden scratchpad; restore as floating.
    local function toggle_desktop_app(class_part, name, command)
        local target

        for _, w in ipairs(hl.get_windows()) do
            if w.class
                and w.class:lower():find(class_part, 1, true)
            then
                target = w
                break
            end
        end

        if not target then
            hl.exec_cmd(command)
            return
        end

        local active = hl.get_active_window()
        local special_name = "special:" .. name
        local parked = target.workspace
            and target.workspace.name == special_name

        -- Hide the focused application without terminating it.
        if not parked and active
            and active.address == target.address
        then
            hl.dispatch(hl.dsp.window.move({
                window = target,
                workspace = special_name,
                follow = false
            }))
            return
        end

        -- Restore into the current normal workspace.
        local ws = hl.get_active_workspace()
        if not ws or not ws.id then return end

        hl.dispatch(hl.dsp.window.move({
            window = target,
            workspace = tostring(ws.id),
            follow = false
        }))

        -- Restore Hermes and ChatGPT as movable windows.
        hl.dispatch(hl.dsp.window.float({
            action = "enable",
            window = target
        }))

        -- Close an old visible scratchpad from the previous setup.
        local special = hl.get_active_special_workspace()
        if special and special.name == special_name then
            hl.dispatch(hl.dsp.workspace.toggle_special(name))
        end

        hl.dispatch(hl.dsp.focus({ window = target }))
    end

    hl.on("input.keyboard.key", function(keycode, _, state)
        -- Ignore key repeats.
        if state == 2 then return end

        local is_modifier = modifier[keycode] ~= nil

        if state == 1 then
            if is_modifier and not any_modifier_held() then
                chord_active = true
                used_other_key = other_key_held()
                launched = false
            end

            pressed[keycode] = true

            if not is_modifier and chord_active then
                used_other_key = true
            end

        elseif state == 0 then
            -- Evaluate the complete chord BEFORE removing
            -- the released modifier.
            if is_modifier
                and pressed[keycode]
                and chord_active
                and not launched
                and not used_other_key
            then
                if held("ctrl") and held("alt") and held("super") then
                    launched = true
                    toggle_desktop_app("hermes", "hermes",
                        "/home/iragonforce/.local/bin/hermes desktop --skip-build")
                elseif not held("ctrl") and held("alt") and held("super") then
                    launched = true
                    toggle_desktop_app("chatgpt", "chatgpt", "chatgpt")
                end
            end

            pressed[keycode] = nil

            -- Allow only one launch per complete chord.
            if not any_modifier_held() then
                chord_active = false
                used_other_key = false
                launched = false
            end
        end
    end)
end
-- END desktop-config modifier chords

-- Command+Shift+V = Clipboard history paste (using cliphist and wofi)
hl.bind("SUPER + SHIFT + V", hl.dsp.exec_cmd("cliphist list | wofi --dmenu -p \"Clipboard\" | cliphist decode | wl-copy"))

-- Command+Backspace = delete from cursor to start-of-line (Ctrl+U)
hl.bind("SUPER + Backspace", hl.dsp.exec_cmd("wtype -M ctrl -k u -m ctrl"))

--#########################
--## MOUSE BINDINGS     ###
--#########################

-- Super + right mouse button resizes the focused window.
-- Left-drag move is intentionally absent to avoid conflicts with fullscreen apps/games.
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { ["mouse"] = true })
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { ["mouse"] = true })

--#########################
--## MEDIA KEYS         ###
--#########################

-- Volume keys show a top-screen OSD and control the current default PipeWire sink.
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("swayosd-client --monitor DP-5 --output-volume raise --max-volume 100"), { ["repeating"] = true, ["locked"] = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("swayosd-client --monitor DP-5 --output-volume lower --max-volume 100"), { ["repeating"] = true, ["locked"] = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("swayosd-client --monitor DP-5 --output-volume mute-toggle --max-volume 100"), { ["repeating"] = true, ["locked"] = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("swayosd-client --monitor DP-5 --input-volume mute-toggle"), { ["repeating"] = true, ["locked"] = true })

-- Mac keyboard function-row fallback. Keep these explicit because this keyboard reports F11/F12.
hl.bind("F11", hl.dsp.exec_cmd("swayosd-client --monitor DP-5 --output-volume lower --max-volume 100"), { ["repeating"] = true, ["locked"] = true })
hl.bind("F12", hl.dsp.exec_cmd("swayosd-client --monitor DP-5 --output-volume raise --max-volume 100"), { ["repeating"] = true, ["locked"] = true })

-- Playback control: qubit via SonoBus/SSH when present, otherwise tensor.
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("~/.local/bin/qubit-media next plain"), { ["locked"] = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("~/.local/bin/qubit-media toggle plain"), { ["locked"] = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("~/.local/bin/qubit-media toggle plain"), { ["locked"] = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("~/.local/bin/qubit-media previous plain"), { ["locked"] = true })


-- Function keys: F1-F12

local function bind_cmd(key, cmd, flags)
    hl.unbind(key)
    hl.bind(key, hl.dsp.exec_cmd(cmd), flags or {})
end

-- F1: Brightness UP
bind_cmd("F1", "~/.local/bin/brightness down")
bind_cmd("XF86MonBrightnessUp", "~/.local/bin/brightness down")

-- F2: Brightness DOWN
bind_cmd("F2", "~/.local/bin/brightness up")
bind_cmd("XF86MonBrightnessDown", "~/.local/bin/brightness up")

-- F3: Mission Control via Hyprspace
-- Requires the Hyprspace plugin.
hl.unbind("F3")
hl.bind("F3", function()
    hl.plugin.overview.toggle("all")
end)

-- F4: Application search
-- Search keys share primary_walker above.


-- F6: Toggle microphone mute
local mic = "swayosd-client --monitor DP-5 --input-volume mute-toggle"
bind_cmd("F6", mic)

-- F7: Previous track
local prev = "~/.local/bin/qubit-media previous osd"
bind_cmd("F7", prev)

-- F8: Play / Pause
local toggle = "~/.local/bin/qubit-media toggle osd"
bind_cmd("F8", toggle)

-- F9: Next track
local next = "~/.local/bin/qubit-media next osd"
bind_cmd("F9", next)

-- F10: Mute speaker audio
local mute = "swayosd-client --monitor DP-5 --output-volume mute-toggle --max-volume 100"
bind_cmd("F10", mute)
bind_cmd("XF86AudioMute", mute)

-- F11: Volume DOWN, repeating
local down = "swayosd-client --monitor DP-5 --output-volume lower --max-volume 100"
bind_cmd("F11", down, { repeating = true })
bind_cmd("XF86AudioLowerVolume", down, { repeating = true })

-- F12: Volume UP, max 100%, repeating
local up = "swayosd-client --monitor DP-5 --output-volume raise --max-volume 100"
bind_cmd("F12", up, { repeating = true })
bind_cmd("XF86AudioRaiseVolume", up, { repeating = true })
--#########################
--## LAYER RULES        ###
--#########################

-- See the Stillwater glass layer rules above.

--#############################
--## WINDOWS AND WORKSPACES ###
--#############################

-- Ignore maximize requests from apps that assume a traditional stacking WM.
hl.window_rule({ ["name"] = "migrated-8", ["suppress_event"] = "maximize", ["match"] = { ["class"] = ".*" } })
-- X11 menu snapshots no longer have the live, alpha-masked lens. Retire
-- these anonymous popups immediately instead of fading the shadow box.
hl.window_rule({ name = "stillwater-menu-exit",
    match = { xwayland = true, float = true, class = "^$", title = "^$", fullscreen = false, pin = false },
    no_initial_focus = true, no_anim = true })

-- Let more of the sheet lens through on Dolphin, without changing other Qt windows.
hl.window_rule({ name = "stillwater-dolphin-glass",
    match = { class = [=[^org\.kde\.dolphin$]=], fullscreen = false },
    opacity = "0.80 override 0.80 override" })
-- Honor activation requests, including when an app launcher reopens an existing window.
hl.config({ misc = { focus_on_activate = true } })

-- Force utility dialogs to float instead of joining the tiling layout.
hl.window_rule({ ["name"] = "migrated-10", ["float"] = true, ["match"] = { ["class"] = "^(pavucontrol)$" } })
hl.window_rule({ ["name"] = "migrated-11", ["float"] = true, ["match"] = { ["class"] = "^(nm-connection-editor)$" } })
hl.window_rule({ ["name"] = "migrated-12", ["float"] = true, ["match"] = { ["class"] = "^(nwg-look)$" } })
hl.window_rule({ ["name"] = "migrated-13", ["float"] = true, ["match"] = { ["title"] = "^(Open File)$" } })
hl.window_rule({ ["name"] = "migrated-14", ["float"] = true, ["match"] = { ["title"] = "^(Save As)$" } })

--#########################
--## WORKSPACE ASSIGNMENTS ##
--#########################

-- Workspace routing:
-- - 1..6 live on the ultrawide
-- - 10 lives on the vertical 4K monitor
-- - `default:true` keeps unassigned/new workspaces on the ultrawide by default
hl.workspace_rule({ ["workspace"] = "1", ["monitor"] = "DP-5", ["default"] = true, ["persistent"] = true })
hl.workspace_rule({ ["workspace"] = "2", ["monitor"] = "DP-5" })
hl.workspace_rule({ ["workspace"] = "3", ["monitor"] = "DP-5" })
hl.workspace_rule({ ["workspace"] = "4", ["monitor"] = "DP-5" })
hl.workspace_rule({ ["workspace"] = "5", ["monitor"] = "DP-5" })
hl.workspace_rule({ ["workspace"] = "6", ["monitor"] = "DP-5" })
hl.workspace_rule({ ["workspace"] = "10", ["monitor"] = "DP-3", ["default"] = true, ["persistent"] = true })
for slot = 1, 9 do
    if slot > 6 then hl.workspace_rule({ workspace = tostring(slot), monitor = "DP-5" }) end
    if slot > 1 then hl.workspace_rule({ workspace = tostring(9 + slot), monitor = "DP-3" }) end
end

-- Headless outputs for Sunshine remote streaming (modeline for 1800x1169@60Hz MacBook Pro 14")
-- These rules apply to any headless output created via sunshine-remote.sh

-- Normal launches use the current workspace. The startup script owns startup placement.
-- Ordinary desktop clients float. Preserve native game, terminal and dialog handling.
hl.window_rule({ name = "stillwater-desktop-float",
    match = { class = [=[(?i)^(obsidian|md\.obsidian\.Obsidian|steam|zen|chatgpt|com\.nousresearch\.hermes|org\.kde\.dolphin|thunar|code|codex|firefox|chromium|proton-mail|tailscale-gui|tailscale|bambu[-_ ]?studio|com\.bambulab\.BambuStudio|org\.gnome\.Calculator|com\.btop\.term)$]=] },
    float = true, center = true, suppress_event = "maximize" })
-- Preserve Steam game fullscreen and immediate mode without forcing a workspace.
hl.window_rule({ ["name"] = "migrated-28", ["fullscreen"] = true, ["match"] = { ["class"] = "^(steam_app_.*)$" } })
hl.window_rule({ ["name"] = "migrated-29", ["immediate"] = true, ["match"] = { ["class"] = "^(steam_app_.*)$" } })
hl.window_rule({ name = "xppen-floating", match = { class = "^(PenTablet)$" }, float = true, size = "900 650", center = true })

-- Let modal child windows follow their parent workspace and retain their own size.
hl.window_rule({ name = "child-dialog-floating", match = { modal = true }, workspace = "unset", float = true, center = true })

-- Browser child windows (including extensions) should float over Zen, not take a tile.
-- Adapted from Hyprland's official "Float browsers' extension windows" snippet.
hl.on("window.open", function(w)
    if w.class ~= "zen" or w.initial_title ~= "Zen Browser" then return end
    if #hl.get_windows({ class = "zen" }) <= 1 then return end
    hl.dispatch(hl.dsp.window.float({ action = "enable", window = w }))
    local sub
    sub = hl.on("window.title", function(tw)
        if tw.address ~= w.address then return end
        if tw.title == "" or tw.title == "Zen Browser" or tw.title == "about:blank" then return end
        sub:remove()
        if tw.title:match("^Extension:") then
            hl.dispatch(hl.dsp.window.resize({ x = 600, y = 650, window = tw }))
            hl.dispatch(hl.dsp.window.center({ window = tw }))
            hl.dispatch(hl.dsp.focus({ window = tw }))

        end
    end)
end)

hl.window_rule({ name = "openrgb-floating", match = { class = "^(org\\.openrgb\\.OpenRGB)$" }, float = true, size = "900 650", center = true })

-- Keep utility windows movable, unpinned and free of compositor decorations.
-- Override the general Steam fullscreen rule for the actual picker only;
-- Wallpaper Engine's blank Wine desktop window has an empty title.
hl.window_rule({ name = "wallpaper-picker-floating", match = { class = "^(steam_app_431960)$", initial_title = "^(Wallpaper UI)$" }, fullscreen = false, float = true, pin = false, size = "1400 900", center = true, decorate = false, border_size = 0, no_shadow = true })

-- Hide Wine-generated border surfaces, not the main Wallpaper UI.
hl.window_rule({
    name = "wallpaper-picker-wine-frames",
    match = {
        class = "^(steam_app_431960)$",
        initial_title = "^$",
        xwayland = true
    },
    opacity = "0.0 override 0.0 override 0.0 override",
    decorate = false,
    border_size = 0,
    no_shadow = true,
    no_focus = true,
    no_anim = true,
    suppress_event = "fullscreen"
})

-- BEGIN wallpaper-wine-fullscreen-guard
-- Prevent invisible Wine border surfaces from taking over a workspace.
hl.on("window.fullscreen", function(w)
    if not w then return end
    if w.class ~= "steam_app_431960" then return end
    if w.title ~= "" then return end

    if w.fullscreen ~= 0 then
        hl.dispatch(hl.dsp.window.fullscreen_state({
            window = w,
            action = "set",
            internal = 0,
            client = 0
        }))
    end
end)
-- END wallpaper-wine-fullscreen-guard

hl.window_rule({ name = "blueman-manager-floating", match = { class = "^(blueman-manager)$" }, float = true, pin = false, size = "900 650", center = true, decorate = false, border_size = 0, no_shadow = true })
hl.window_rule({ name = "solaar-floating", match = { class = "^(solaar)$" }, float = true, pin = false, size = "900 650", center = true, decorate = false, border_size = 0, no_shadow = true })

hl.on("hyprland.start", function()
    hl.exec_cmd("~/.config/hypr/scripts/audio-start.sh")
    hl.exec_cmd("~/.config/hypr/scripts/session-start.sh")
end)

hl.config({ render = { cm_auto_hdr = 0 } })

-- Added by hyprmoncfg: its generated monitor rules load last, so nothing before this can override the applied layout.
do local path = os.getenv("HOME") .. "/.config/hypr/hyprmoncfg-monitors.lua"; local file = io.open(path, "r"); if file then file:close(); dofile(path) end end
