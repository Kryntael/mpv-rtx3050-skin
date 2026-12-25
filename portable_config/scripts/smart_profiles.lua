-- =============================================================================
--  smart_profiles.lua — CineAnime RTX 3050 6GB Smart Pipeline Controller
--  Automatically picks the optimal shader chain for Anime vs Movies/TV
--  across SD / HD / FHD / 4K / 8K resolutions, plus Eco (Battery) mode.
--
--  Hotkeys (configured in input.conf):
--    Ctrl+A : Auto-Detect mode (re-evaluates current file)
--    Ctrl+N : Force Anime mode
--    Ctrl+M : Force Movies / TV (Cinema) mode
--    Ctrl+P : Toggle Eco / Battery Saver mode
--    K      : Flash active pipeline info on OSD
-- =============================================================================

local mp = require("mp")
local utils = require("mp.utils")

local state = {
    mode = "auto",          -- "auto" | "anime" | "cinema" | "eco"
    detected_kind = "unknown",
    res_tier = "unknown",
    active_chain = "none",
    reason = "",
    timer = nil,
}

-- Release groups / folder keywords strongly indicating Anime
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
    "ova",
    "oad",
}

-- Folder keywords strongly indicating Live-Action Movies / TV Shows
local cinema_keywords = {
    "[/\\]movies[/\\]",
    "[/\\]films[/\\]",
    "[/\\]cinema[/\\]",
    "[/\\]tv[/\\]",
    "[/\\]tv shows[/\\]",
    "[/\\]series[/\\]",
    "[/\\]documentaries[/\\]",
    "remux",
    "yify",
    "yts",
    "rarbg",
    "amzn",
    "nf%.web",
    "hmax",
    "dsnp",
    "atvp",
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

    -- 1. Explicit folder / release-group matches
    local hit_anime = matches_any(combined, anime_keywords)
    if hit_anime then
        return "anime", "keyword (" .. hit_anime:gsub("%%", "") .. ")"
    end

    local hit_cinema = matches_any(combined, cinema_keywords)
    if hit_cinema then
        return "cinema", "keyword (" .. hit_cinema:gsub("%%", "") .. ")"
    end

    -- 2. Track heuristic: Japanese audio + ASS/SSA styled subtitles => almost always Anime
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

    -- 3. Default to Movies/TV (Cinema) so live-action never gets over-smoothed
    return "cinema", "default (live-action safe)"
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

local function set_shaders(list)
    mp.commandv("change-list", "glsl-shaders", "clr", "all")
    for _, sh in ipairs(list) do
        mp.commandv("change-list", "glsl-shaders", "append", "~~/shaders/" .. sh)
    end
end

local function is_audio_or_image()
    local w = mp.get_property_number("video-params/w")
    if not w or w <= 0 then return true end
    local tracks = mp.get_property_native("track-list") or {}
    for _, t in ipairs(tracks) do
        if t.type == "video" and t.selected then
            if t.albumart or t.image then
                return true
            end
        end
    end
    return false
end

local function show_info(duration)
    local dur = duration or 3500
    local w = mp.get_property_number("video-params/w") or 0
    local h = mp.get_property_number("video-params/h") or 0
    local hw = mp.get_property("hwdec-current") or "none"
    local codec = mp.get_property("video-codec") or "unknown"
    local primaries = mp.get_property("video-params/primaries") or ""
    local gamma = mp.get_property("video-params/gamma") or ""
    local is_hdr = (primaries == "bt.2020" and (gamma == "pq" or gamma == "hlg"))
    local hdr_tag = is_hdr and " | HDR" or ""
    local mode_label = state.mode:upper()
    if state.mode == "auto" then
        mode_label = "AUTO -> " .. state.detected_kind:upper()
    end

    local msg = string.format(
        "CineAnime RTX 3050 [%s]\nRes: %dx%d (%s%s) | %s | HWDEC: %s\nPipeline: %s",
        mode_label, w, h, state.res_tier, hdr_tag, codec, hw, state.active_chain
    )
    if state.mode == "auto" and state.reason ~= "" then
        msg = msg .. "\nDetect: " .. state.reason
    end
    mp.osd_message(msg, dur / 1000)
end

local function apply_pipeline(notify)
    if is_audio_or_image() then
        state.detected_kind = "media"
        state.res_tier = "N/A"
        state.active_chain = "Bypass (Audio/Image)"
        mp.set_property("user-data/smart_profile", "audio")
        return
    end

    local w = mp.get_property_number("video-params/w") or 0
    local h = mp.get_property_number("video-params/h") or 0
    local tier = get_res_tier(w, h)
    state.res_tier = tier

    -- Eco / Battery Mode always overrides
    if state.mode == "eco" then
        set_shaders({})
        mp.commandv("apply-profile", "Eco-Battery")
        state.active_chain = "Eco-Battery (Zero shaders, cool & quiet)"
        mp.set_property("user-data/smart_profile", "eco")
        if notify then show_info(2600) end
        return
    end

    -- 8K VRAM Safety Guard (RTX 3050 6GB)
    if tier == "8K" then
        set_shaders({})
        mp.set_property("deband", "no")
        state.active_chain = "8K Hardware Bypass (6GB VRAM Guard)"
        mp.set_property("user-data/smart_profile", "8k-bypass")
        if notify then show_info(3000) end
        return
    end

    local kind, reason = state.mode, "manual override"
    if state.mode == "auto" then
        kind, reason = detect_content_kind()
    end
    state.detected_kind = kind
    state.reason = reason

    -- Restore normal quality flags in case user exited Eco mode
    mp.set_property("scale", "ewa_lanczossharp")
    mp.set_property("cscale", "ewa_lanczossharp")
    mp.set_property("dscale", "mitchell")
    mp.set_property("correct-downscaling", "yes")
    mp.set_property("sigmoid-upscaling", "yes")
    mp.set_property("dither-depth", "auto")
    mp.set_property("framedrop", "vo")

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
        -- Movies / TV (Live-Action / Cinema)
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
        mp.set_property("user-data/smart_profile", "cinema-" .. tier:lower())
    end

    if notify then
        show_info(2600)
    end
end

local function schedule_apply()
    if state.timer then
        state.timer:kill()
    end
    -- Small delay ensures video-params & track-list are populated after file-loaded
    state.timer = mp.add_timeout(0.25, function()
        apply_pipeline(false)
    end)
end

mp.register_event("file-loaded", schedule_apply)
mp.observe_property("video-params/h", "number", function(_, val)
    if val and val > 0 then
        schedule_apply()
    end
end)

-- Keybindings / uosc menu commands
mp.add_key_binding(nil, "mode-auto", function()
    state.mode = "auto"
    apply_pipeline(true)
end)

mp.add_key_binding(nil, "mode-anime", function()
    state.mode = "anime"
    apply_pipeline(true)
end)

mp.add_key_binding(nil, "mode-cinema", function()
    state.mode = "cinema"
    apply_pipeline(true)
end)

mp.add_key_binding(nil, "toggle-eco", function()
    if state.mode == "eco" then
        state.mode = "auto"
    else
        state.mode = "eco"
    end
    apply_pipeline(true)
end)

mp.add_key_binding(nil, "show-info", function()
    show_info(4500)
end)
