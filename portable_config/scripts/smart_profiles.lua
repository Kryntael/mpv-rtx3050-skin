-- =============================================================================
--  smart_profiles.lua — CineAnime RTX 3050 6GB Smart Controller (v1.1.0)
--  Features:
--    * Auto-detects Anime vs TV Shows vs Movies via keywords + track heuristic
--    * Picks RTX 3050 6GB-tuned shader chain by resolution (SD/HD/FHD/4K/8K)
--    * Tracks manual preset picks (Ctrl+1..0) so resizing NEVER clobbers them
--    * Drives live dynamic uosc toolbar buttons (smart_mode & eco_toggle)
--    * Interactive Glass Control Panel (Ctrl+E or click the Smart Mode button)
-- =============================================================================

local mp = require("mp")
local utils = require("mp.utils")

local state = {
    mode = "auto",            -- "auto" | "anime" | "cinema" | "eco"
    detected_kind = "cinema", -- "anime" | "tv" | "movie"
    res_tier = "unknown",
    active_chain = "Default",
    manual_preset = nil,      -- non-nil when user picks Ctrl+1..0 / menu preset
    reason = "",
    timer = nil,
    last_file = nil,
    menu_open = false,
}

local anime_keywords = {
    "[/\\]anime[/\\]",
    "[/\\]donghua[/\\]",
    "subsplease",
    "erai%-raws",
    "horriblesubs",
    "hatsubs",
    "judas",
    "ember",
    "asw",
    "commie",
    "kametsu",
    "mtbb",
    "gjm",
    "goodjob!media",
    "animepahe",
    "nyaa",
    "damedesuyo",
    "chihiro",
    "coalgirls",
    "yameii",
    "kawaiika",
    "reinforce",
    "vcb%-studio",
    "ncop",
    "nced",
    "[^a-z]ova[^a-z]",
    "[^a-z]oad[^a-z]",
}

local tv_keywords = {
    "[/\\]tv[/\\]",
    "[/\\]tv shows[/\\]",
    "[/\\]series[/\\]",
    "s%d%de%d%d",
    "season[%s%.%-_]%d+",
    "%d+x%d%d",
}

local movie_keywords = {
    "[/\\]movies[/\\]",
    "[/\\]films[/\\]",
    "[/\\]cinema[/\\]",
    "remux",
    "yify",
    "yts",
    "rarbg",
    "imax",
    "uhd%.bluray",
}

local function matches_any(text, patterns)
    if not text or text == "" then return nil end
    local lower = text:lower()
    for _, pat in ipairs(patterns) do
        if lower:find(pat) then
            return pat
        end
    end
    return nil
end

local function detect_content_kind()
    local path = mp.get_property("path", "")
    local filename = mp.get_property("filename", "")
    local combined = path .. " " .. filename

    local hit_anime = matches_any(combined, anime_keywords)
    if hit_anime then
        return "anime", "keyword (" .. hit_anime:gsub("%%", "") .. ")"
    end

    -- Track heuristic: Japanese audio + ASS/SSA styled subs => Anime
    local tracks = mp.get_property_native("track-list") or {}
    local has_jp_audio = false
    local has_ass_sub = false
    for _, t in ipairs(tracks) do
        local lang = (t.lang or ""):lower()
        local codec = (t.codec or ""):lower()
        if t.type == "audio" and (lang == "jpn" or lang == "ja" or lang == "jp") then
            has_jp_audio = true
        end
        if t.type == "sub" and (codec == "ass" or codec == "ssa") then
            has_ass_sub = true
        end
    end
    if has_jp_audio and has_ass_sub then
        return "anime", "track (JPN audio + ASS subs)"
    end

    local hit_tv = matches_any(combined, tv_keywords)
    if hit_tv then
        return "tv", "keyword (" .. hit_tv:gsub("%%", "") .. ")"
    end

    local hit_movie = matches_any(combined, movie_keywords)
    if hit_movie then
        return "movie", "keyword (" .. hit_movie:gsub("%%", "") .. ")"
    end

    return "movie", "default (live-action safe)"
end

local function get_res_tier(w, h)
    if not w or not h or w <= 0 or h <= 0 then
        return "unknown"
    end
    if h > 2160 or w > 3840 then
        return "8K"
    elseif h >= 1800 or w >= 3200 then
        return "4K"
    elseif h >= 900 or w >= 1600 then
        return "FHD"
    elseif h >= 576 or w >= 1024 then
        return "HD"
    else
        return "SD"
    end
end

local function is_hdr()
    local primaries = mp.get_property("video-params/primaries") or ""
    local gamma = mp.get_property("video-params/gamma") or ""
    return (primaries == "bt.2020" and (gamma == "pq" or gamma == "hlg"))
end

local function set_shaders(list)
    mp.commandv("change-list", "glsl-shaders", "clr", "")
    for _, sh in ipairs(list) do
        mp.commandv("change-list", "glsl-shaders", "append", "~~/shaders/" .. sh)
    end
end

local function is_audio_or_image()
    local w = mp.get_property_number("video-params/w")
    if not w or w <= 0 then return true end
    local tracks = mp.get_property_native("track-list") or {}
    for _, t in ipairs(tracks) do
        if t.type == "video" and t.selected and (t.albumart or t.image) then
            return true
        end
    end
    return false
end

local function update_uosc_buttons()
    local icon, badge, active, tip

    if state.mode == "eco" then
        icon = "bolt"
        badge = "ECO"
        active = true
        tip = "Eco Mode (Zero shaders) — Click for Control Panel"
    elseif state.manual_preset then
        icon = "tune"
        badge = "M"
        active = true
        tip = "Manual: " .. state.manual_preset .. " — Click for Control Panel"
    elseif state.mode == "anime" then
        icon = "palette"
        badge = "AN"
        active = true
        tip = "Forced Anime (" .. state.res_tier .. ") — Click for Control Panel"
    elseif state.mode == "cinema" then
        icon = "movie"
        badge = "MV"
        active = true
        tip = "Forced Cinema (" .. state.res_tier .. ") — Click for Control Panel"
    else
        icon = "auto_awesome"
        badge = (state.detected_kind == "anime") and "A" or (state.detected_kind == "tv" and "TV" or "C")
        active = false
        tip = string.format("Auto -> %s (%s) — Click for Control Panel", state.detected_kind:upper(), state.res_tier)
    end

    mp.commandv("script-message-to", "uosc", "set-button", "smart_mode", utils.format_json({
        icon = icon,
        badge = badge,
        active = active,
        tooltip = tip,
        command = "script-binding smart_profiles/open-menu",
    }))

    mp.commandv("script-message-to", "uosc", "set-button", "eco_toggle", utils.format_json({
        icon = "bolt",
        active = (state.mode == "eco"),
        tooltip = (state.mode == "eco") and "Eco / Battery Mode: ON (Click to restore)" or "Eco / Battery Mode: OFF (Ctrl+P)",
        command = "script-binding smart_profiles/toggle-eco",
    }))
end

local function show_info(duration)
    local dur = duration or 3.5
    local w = mp.get_property_number("video-params/w") or 0
    local h = mp.get_property_number("video-params/h") or 0
    local hw = mp.get_property("hwdec-current") or "none"
    local codec = mp.get_property("video-codec") or "unknown"
    local hdr_tag = is_hdr() and " | HDR" or ""
    local mode_label
    if state.manual_preset then
        mode_label = "MANUAL: " .. state.manual_preset
    elseif state.mode == "auto" then
        mode_label = "AUTO -> " .. state.detected_kind:upper()
    else
        mode_label = state.mode:upper()
    end

    local msg = string.format(
        "CineAnime RTX 3050 [%s]\nRes: %dx%d (%s%s) | %s | HWDEC: %s\nPipeline: %s",
        mode_label, w, h, state.res_tier, hdr_tag, codec, hw, state.active_chain
    )
    if state.mode == "auto" and not state.manual_preset and state.reason ~= "" then
        msg = msg .. "\nDetect: " .. state.reason
    end
    mp.osd_message(msg, dur)
end

local function restore_quality_baseline()
    mp.set_property("scale", "ewa_lanczossharp")
    mp.set_property("cscale", "ewa_lanczossharp")
    mp.set_property("dscale", "mitchell")
    mp.set_property("correct-downscaling", "yes")
    mp.set_property("sigmoid-upscaling", "yes")
    mp.set_property("dither-depth", "auto")
    mp.set_property("framedrop", "vo")
    mp.set_property("hdr-compute-peak", is_hdr() and "yes" or "no")
end

local function apply_pipeline(notify, force)
    if state.manual_preset and not force then
        update_uosc_buttons()
        return
    end

    if is_audio_or_image() then
        state.detected_kind = "media"
        state.res_tier = "N/A"
        state.active_chain = "Bypass (Audio / Image)"
        mp.set_property("user-data/smart_profile", "audio")
        update_uosc_buttons()
        return
    end

    local w = mp.get_property_number("video-params/w") or 0
    local h = mp.get_property_number("video-params/h") or 0
    local tier = get_res_tier(w, h)
    state.res_tier = tier

    -- Eco / Battery Mode overrides everything
    if state.mode == "eco" then
        set_shaders({})
        mp.set_property("deband", "no")
        mp.set_property("scale", "spline36")
        mp.set_property("cscale", "bilinear")
        mp.set_property("dscale", "bilinear")
        mp.set_property("correct-downscaling", "no")
        mp.set_property("linear-downscaling", "no")
        mp.set_property("sigmoid-upscaling", "no")
        mp.set_property("dither-depth", "no")
        mp.set_property("hdr-compute-peak", "no")
        mp.set_property("interpolation", "no")
        mp.set_property("video-sync", "audio")
        mp.set_property("framedrop", "vo")
        state.active_chain = "Eco-Battery (Zero shaders, cool & quiet)"
        mp.set_property("user-data/smart_profile", "eco")
        update_uosc_buttons()
        if notify then show_info(2.5) end
        return
    end

    -- 8K VRAM Safety Guard (RTX 3050 6GB)
    if tier == "8K" then
        set_shaders({})
        mp.set_property("deband", "no")
        mp.set_property("linear-downscaling", "no")
        mp.set_property("scale", "spline36")
        mp.set_property("cscale", "bilinear")
        mp.set_property("dscale", "bilinear")
        state.active_chain = "8K Hardware Bypass (6GB VRAM Guard)"
        mp.set_property("user-data/smart_profile", "8k-bypass")
        update_uosc_buttons()
        if notify then show_info(3.0) end
        return
    end

    local kind, reason = state.mode, "manual override"
    if state.mode == "auto" then
        kind, reason = detect_content_kind()
    end
    state.detected_kind = kind
    state.reason = reason

    restore_quality_baseline()

    if kind == "anime" then
        mp.set_property("deband", "yes")
        mp.set_property_number("deband-iterations", 2)
        mp.set_property_number("deband-grain", tier == "SD" and 12 or 8)
        mp.set_property_number("deband-threshold", tier == "SD" and 44 or 38)
        mp.set_property("linear-downscaling", "no")

        if tier == "SD" then
            set_shaders({ "AniSD_ArtCNN_C4F32_i4.glsl", "ssimds.glsl" })
            state.active_chain = "AniSD ArtCNN + SSimDownscaler + Deband"
        elseif tier == "HD" then
            set_shaders({ "Ani4Kv2_ArtCNN_C4F32_i2.glsl", "ssimds.glsl" })
            state.active_chain = "Ani4Kv2 ArtCNN + SSimDownscaler + Deband"
        elseif tier == "FHD" then
            set_shaders({ "krigbl.glsl", "A4K_Clamp_Highlights.glsl", "A4K_Restore_CNN_Soft_M.glsl", "ssimds.glsl" })
            state.active_chain = "KrigBilateral + A4K Restore Soft + SSimDS + Deband"
        else -- 4K
            set_shaders({ "ssimds.glsl" })
            state.active_chain = "4K Native + SSimDownscaler + Light Deband"
        end
        mp.set_property("user-data/smart_profile", "anime-" .. tier:lower())
    else
        -- Movies & TV Shows (Live-Action / Cinema)
        mp.set_property("deband", "no")
        mp.set_property("linear-downscaling", "no")

        if tier == "SD" then
            set_shaders({ "nnedi3_nns32_win8x4.glsl", "krigbl.glsl", "ssimds.glsl" })
            state.active_chain = "NNEDI3 32 + KrigBilateral + SSimDownscaler"
        elseif tier == "HD" or tier == "FHD" then
            set_shaders({ "CuNNy-4x24-DS-Q.glsl", "krigbl.glsl", "ssimds.glsl" })
            state.active_chain = "CuNNy 4x24 (dp4a) + KrigBilateral + SSimDS"
        else -- 4K
            set_shaders({ "ssimsr.glsl", "ssimds.glsl" })
            state.active_chain = "4K SSimSuperRes + SSimDownscaler"
        end
        mp.set_property("user-data/smart_profile", kind .. "-" .. tier:lower())
    end

    update_uosc_buttons()
    if notify then show_info(2.6) end
end

local function schedule_apply(force)
    if state.timer then state.timer:kill() end
    state.timer = mp.add_timeout(0.25, function()
        apply_pipeline(false, force)
    end)
end

-- Interactive Glass Control Panel (uosc native menu)
local function build_menu()
    local w = mp.get_property_number("video-params/w") or 0
    local h = mp.get_property_number("video-params/h") or 0
    local hw = mp.get_property("hwdec-current") or "none"
    local codec = mp.get_property("video-codec") or "unknown"
    local hdr_tag = is_hdr() and " · HDR" or ""
    local deband_on = mp.get_property_bool("deband", false)
    local interp_on = mp.get_property_bool("interpolation", false)
    local ass_ovr = mp.get_property("sub-ass-override", "no")
    local skip_on = mp.get_property("user-data/skip_intro_enabled", "yes") == "yes"

    local items = {
        {
            title = string.format("%dx%d (%s%s) · %s · %s", w, h, state.res_tier, hdr_tag, codec, hw),
            hint = state.detected_kind:upper(),
            selectable = false,
            italic = true,
        },
        {
            title = "Active: " .. state.active_chain,
            selectable = false,
            muted = true,
        },
        -- Modes
        {
            title = "Auto-Detect (Anime / TV / Movie)",
            hint = "Ctrl+A",
            icon = (state.mode == "auto" and not state.manual_preset) and "check" or "auto_awesome",
            active = (state.mode == "auto" and not state.manual_preset),
            value = { "script-binding", "smart_profiles/mode-auto" },
        },
        {
            title = "Force Anime Mode",
            hint = "Ctrl+N",
            icon = (state.mode == "anime" and not state.manual_preset) and "check" or "palette",
            active = (state.mode == "anime" and not state.manual_preset),
            value = { "script-binding", "smart_profiles/mode-anime" },
        },
        {
            title = "Force Movies / TV (Cinema)",
            hint = "Ctrl+M",
            icon = (state.mode == "cinema" and not state.manual_preset) and "check" or "movie",
            active = (state.mode == "cinema" and not state.manual_preset),
            value = { "script-binding", "smart_profiles/mode-cinema" },
        },
        {
            title = "Eco / Battery Saver (Zero Shaders)",
            hint = "Ctrl+P",
            icon = (state.mode == "eco") and "check" or "bolt",
            active = (state.mode == "eco"),
            value = { "script-binding", "smart_profiles/toggle-eco" },
        },
        -- Submenus for presets & toggles
        {
            title = "Anime Shader Presets",
            icon = "palette",
            items = {
                { title = "Ani4Kv2 ArtCNN (HD Anime)", hint = "Ctrl+1", value = 'apply-profile Anime-ArtCNN; script-message smart-profile-manual "Ani4Kv2 ArtCNN"' },
                { title = "AniSD ArtCNN (SD / DVD Anime)", hint = "Ctrl+2", value = 'apply-profile Anime-ArtCNN-SD; script-message smart-profile-manual "AniSD ArtCNN"' },
                { title = "Anime4K Restore Soft (1080p)", hint = "Ctrl+3", value = 'apply-profile Anime4K-Restore; script-message smart-profile-manual "A4K Restore Soft"' },
                { title = "Anime4K Mode A (Crisp Upscale)", hint = "Ctrl+4", value = 'apply-profile Anime4K-ModeA; script-message smart-profile-manual "A4K Mode A (Crisp)"' },
                { title = "Anime4K Mode B (Denoise + Upscale)", hint = "Ctrl+5", value = 'apply-profile Anime4K-ModeB; script-message smart-profile-manual "A4K Mode B (Denoise)"' },
                { title = "Clear All Shaders", hint = "C", icon = "layers_clear", value = 'change-list glsl-shaders clr ""; script-message smart-profile-manual "Shaders Cleared"' },
            },
        },
        {
            title = "Movies / TV Shader Presets",
            icon = "movie",
            items = {
                { title = "CuNNy 4x24 DS dp4a (Fast Ampere)", hint = "Ctrl+6", value = 'apply-profile Cinema-CuNNy; script-message smart-profile-manual "CuNNy 4x24 (dp4a)"' },
                { title = "CuNNy 8x32 DS dp4a (Max HQ)", hint = "Ctrl+7", value = 'apply-profile Cinema-CuNNy-HQ; script-message smart-profile-manual "CuNNy 8x32 (HQ)"' },
                { title = "CuNNy 4x16 SOFT (Film Grain)", hint = "Ctrl+8", value = 'apply-profile Cinema-CuNNy-Soft; script-message smart-profile-manual "CuNNy 4x16 (Soft)"' },
                { title = "FSRCNNX x2 8 (Balanced)", hint = "Ctrl+9", value = 'apply-profile Cinema-FSRCNNX; script-message smart-profile-manual "FSRCNNX x2 8"' },
                { title = "NNEDI3 32 (Universal Clean)", hint = "Ctrl+0", value = 'apply-profile Cinema-NNEDI3; script-message smart-profile-manual "NNEDI3 32"' },
                { title = "NNEDI3 64 (HQ 480p-720p)", value = 'apply-profile Cinema-NNEDI3-Plus; script-message smart-profile-manual "NNEDI3 64"' },
                { title = "RAVU Zoom AR r3", value = 'apply-profile Ravu-Zoom; script-message smart-profile-manual "RAVU Zoom AR r3"' },
                { title = "NVIDIA RTX VSR (D3D11)", value = 'apply-profile RTX-VSR-D3D11; script-message smart-profile-manual "RTX VSR (D3D11)"' },
                { title = "Clear All Shaders", hint = "C", icon = "layers_clear", value = 'change-list glsl-shaders clr ""; script-message smart-profile-manual "Shaders Cleared"' },
            },
        },
        {
            title = "Quick Toggles",
            icon = "tune",
            items = {
                {
                    title = "Smooth-Motion (120-165 Hz)",
                    hint = interp_on and "ON (Shift+G)" or "OFF (Shift+G)",
                    icon = interp_on and "check" or "speed",
                    active = interp_on,
                    value = { "script-binding", "smart_profiles/toggle-smooth-motion" },
                },
                {
                    title = "Debanding",
                    hint = deband_on and "ON (D)" or "OFF (D)",
                    icon = deband_on and "check" or "auto_fix_high",
                    active = deband_on,
                    value = { "cycle", "deband" },
                },
                {
                    title = "ASS Subtitle Override",
                    hint = ass_ovr .. " (Shift+T)",
                    icon = "subtitles",
                    active = (ass_ovr ~= "no"),
                    value = { "cycle-values", "sub-ass-override", "no", "yes", "force" },
                },
                {
                    title = "Skip OP / ED Prompt",
                    hint = skip_on and "ON" or "OFF",
                    icon = skip_on and "check" or "info",
                    active = skip_on,
                    value = { "script-message", "toggle-skip-intro" },
                },
                {
                    title = "Dialogue Boost (Speech Normalizer)",
                    icon = "record_voice_over",
                    value = { "script-binding", "afilter/toggle-snm" },
                },
                {
                    title = "3D Headphone Surround (SOFA HRTF)",
                    icon = "surround_sound",
                    value = { "script-binding", "afilter/toggle-sfa" },
                },
                {
                    title = "Dynamic Range Compressor (DRC)",
                    icon = "graphic_eq",
                    value = { "script-binding", "afilter/toggle-drc" },
                },
                {
                    title = "Search Subtitle Lines",
                    hint = "Ctrl+F",
                    icon = "search",
                    value = { "script-binding", "subtitle_lines/list_subtitles" },
                },
                {
                    title = "Stats & GPU Info",
                    hint = "Shift+I",
                    icon = "analytics",
                    value = { "script-binding", "stats/display-stats-toggle" },
                },
            },
        },
        {
            title = "Custom Fonts (Subtitle & UI)",
            icon = "font_download",
            items = {
                {
                    title = "Subtitle Font",
                    icon = "subtitles",
                    hint = mp.get_property("sub-font", "Netflix Sans"),
                    items = (function()
                        local cur = mp.get_property("sub-font", "Netflix Sans")
                        local fonts = {
                            { name = "Netflix Sans", hint = "Cinema (Default)" },
                            { name = "Clear Sans", hint = "Clean Balanced" },
                            { name = "Futura PT Medium", hint = "Geometric Cinema" },
                            { name = "Roboto", hint = "Modern Neutral" },
                            { name = "MADE TOMMY", hint = "Bold Modern" },
                            { name = "Rosario", hint = "Anime Fansub" },
                            { name = "Anime Ace 2.0 BB", hint = "Manga / Comic" },
                            { name = "Hey Comic", hint = "Playful Anime" },
                        }
                        local out = {}
                        for _, f in ipairs(fonts) do
                            local active = (cur == f.name)
                            table.insert(out, {
                                title = f.name,
                                hint = active and "ACTIVE" or f.hint,
                                icon = active and "check" or "text_fields",
                                active = active,
                                value = { "script-message-to", mp.get_script_name(), "set-sub-font", f.name },
                            })
                        end
                        return out
                    end)(),
                },
                {
                    title = "UI / Menu Font",
                    icon = "style",
                    hint = mp.get_property("osd-font", "Netflix Sans"),
                    items = (function()
                        local cur = mp.get_property("osd-font", "Netflix Sans")
                        local fonts = {
                            { name = "Netflix Sans", hint = "Cinema (Default)" },
                            { name = "Clear Sans", hint = "Clean Bold" },
                            { name = "Futura PT Medium", hint = "Geometric Sleek" },
                            { name = "Roboto", hint = "Crisp Minimal" },
                            { name = "MADE TOMMY", hint = "Modern Rounded" },
                            { name = "JetBrains Mono", hint = "Monospace Tech" },
                        }
                        local out = {}
                        for _, f in ipairs(fonts) do
                            local active = (cur == f.name)
                            table.insert(out, {
                                title = f.name,
                                hint = active and "ACTIVE" or f.hint,
                                icon = active and "check" or "text_fields",
                                active = active,
                                value = { "script-message-to", mp.get_script_name(), "set-ui-font", f.name },
                            })
                        end
                        return out
                    end)(),
                },
            },
        },
        {
            title = "Clear All Shaders",
            hint = "C",
            icon = "layers_clear",
            value = 'change-list glsl-shaders clr ""; script-message smart-profile-manual "Shaders Cleared"',
        },
    }

    return {
        type = "cineanime-panel",
        title = "CineAnime RTX 3050 Control Panel",
        items = items,
        on_close = { "script-message-to", mp.get_script_name(), "panel-closed" },
    }
end

-- Persistent Custom Fonts (saved to script-opts/custom-fonts.conf)
local fonts_conf_path = mp.command_native({ "expand-path", "~~/script-opts/custom-fonts.conf" })

local function save_fonts(sub_font, ui_font)
    local f = io.open(fonts_conf_path, "w")
    if not f then return end
    f:write("sub-font=" .. (sub_font or mp.get_property("sub-font", "Netflix Sans")) .. "\n")
    f:write("osd-font=" .. (ui_font or mp.get_property("osd-font", "Netflix Sans")) .. "\n")
    f:close()
end

local function load_saved_fonts()
    local f = io.open(fonts_conf_path, "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^([^=]+)=(.+)$")
        if k == "sub-font" and v ~= "" then
            mp.set_property("sub-font", v)
        elseif k == "osd-font" and v ~= "" then
            mp.set_property("osd-font", v)
        end
    end
    f:close()
end

mp.register_script_message("set-sub-font", function(font_name)
    if not font_name or font_name == "" then return end
    mp.set_property("sub-font", font_name)
    save_fonts(font_name, nil)
    mp.osd_message("Subtitle Font: " .. font_name, 2.0)
end)

mp.register_script_message("set-ui-font", function(font_name)
    if not font_name or font_name == "" then return end
    mp.set_property("osd-font", font_name)
    save_fonts(nil, font_name)
    mp.osd_message("UI Font: " .. font_name .. " (menus update live)", 2.2)
end)

local function open_menu()
    local json = utils.format_json(build_menu())
    mp.commandv("script-message-to", "uosc", "open-menu", json)
    state.menu_open = true
end

mp.register_script_message("panel-closed", function()
    state.menu_open = false
end)

-- Track manual preset switches from input.conf / menus so auto-detect never clobbers them
mp.register_script_message("smart-profile-manual", function(label)
    state.manual_preset = label or "Custom"
    state.active_chain = state.manual_preset .. " (Manual)"
    mp.set_property("user-data/smart_profile", "manual")
    update_uosc_buttons()
    mp.osd_message("Preset: " .. state.manual_preset, 2.0)
end)

mp.register_event("file-loaded", function()
    local path = mp.get_property("path", "")
    if path ~= state.last_file then
        state.last_file = path
        state.manual_preset = nil
    end
    schedule_apply(true)
end)

mp.observe_property("video-params/h", "number", function(_, val)
    if val and val > 0 and not state.manual_preset then
        schedule_apply(false)
    end
end)

-- Keybindings / uosc commands
mp.add_key_binding(nil, "open-menu", open_menu)

mp.add_key_binding(nil, "mode-auto", function()
    state.mode = "auto"
    state.manual_preset = nil
    apply_pipeline(true, true)
end)

mp.add_key_binding(nil, "mode-anime", function()
    state.mode = "anime"
    state.manual_preset = nil
    apply_pipeline(true, true)
end)

mp.add_key_binding(nil, "mode-cinema", function()
    state.mode = "cinema"
    state.manual_preset = nil
    apply_pipeline(true, true)
end)

mp.add_key_binding(nil, "toggle-eco", function()
    if state.mode == "eco" then
        state.mode = "auto"
    else
        state.mode = "eco"
    end
    state.manual_preset = nil
    apply_pipeline(true, true)
end)

mp.add_key_binding(nil, "toggle-smooth-motion", function()
    local cur = mp.get_property_bool("interpolation", false)
    if cur then
        mp.set_property("interpolation", "no")
        mp.set_property("video-sync", "audio")
        mp.osd_message("Smooth-Motion: OFF (Reference timing)", 2.0)
    else
        mp.set_property("video-sync", "display-resample")
        mp.set_property("interpolation", "yes")
        mp.osd_message("Smooth-Motion: ON (120-165 Hz)", 2.0)
    end
end)

mp.add_key_binding(nil, "show-info", function()
    show_info(4.5)
end)

-- Load saved fonts & initialize button states immediately on script startup
load_saved_fonts()
mp.add_timeout(0.2, update_uosc_buttons)
