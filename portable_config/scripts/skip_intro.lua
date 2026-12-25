-- =============================================================================
--  skip_intro.lua — Smart OP / ED / Intro / Recap / Preview Skip Prompt
--  Upgraded from Chinna95P/mpv-anime-build:
--    - Uses modern mp.create_osd_overlay("ass-events") (zero conflict with uosc)
--    - Glass Cinema Dark amber styling + Clear Sans Bold font
--    - Positioned above uosc timeline (y=915 on 1080p canvas)
--    - Supports English + Japanese + Romaji chapters (Anime & TV Shows)
-- =============================================================================

local mp = require("mp")

local opts = {
    enabled = true,
    skip_key = "ENTER",
    timeout = 6.0,
}

local categories = {
    {
        label = "OP",
        keywords = {
            "opening", " op ", "♪ op", "♪op", "^op$", "op%d", "theme song", "main theme",
            "オープニング", "オープニングテーマ", "opテーマ", "主題歌",
            "ncop", "creditless op", "creditless opening"
        }
    },
    {
        label = "ED",
        keywords = {
            "ending", " ed ", "♪ ed", "♪ed", "^ed$", "ed%d", "credits", "outro", "end roll",
            "エンディング", "エンディングテーマ", "edテーマ", "結び",
            "nced", "creditless ed", "creditless ending"
        }
    },
    {
        label = "PV",
        keywords = {
            "preview", " pv ", "^pv$", "pv%d", "trailer", "next episode",
            "予告", "次回予告", "特報", "プロモーション", "jikai", "yokoku"
        }
    },
    {
        label = "Intro",
        keywords = {
            "intro", "introduction", "prologue", "cold open", "recap", "previously",
            "アバン", "アバンタイトル", "序章", "前説"
        }
    }
}

-- ASS BGR colors matching Glass Cinema Dark palette
local label_colors = {
    OP    = "80DE4A", -- Emerald (#4ade80)
    ED    = "F8BD38", -- Sky (#38bdf8)
    PV    = "008CFB", -- Cinema Amber (#fb8c00)
    Intro = "FC84C0", -- Soft Violet (#c084fc)
}

local overlay = mp.create_osd_overlay("ass-events")
overlay.res_x = 1920
overlay.res_y = 1080

local state = {
    key_bound = false,
    mouse_bound = false,
    active_label = nil,
    is_skipping = false,
    timer = nil,
    current_chapter_idx = -1,
    remaining_seconds = 0,
    cached_chapters = nil,
}

local function clear_overlay()
    overlay.data = ""
    overlay:update()
end

local function unbind_all()
    if state.key_bound then
        mp.remove_key_binding("skip-intro-action")
        state.key_bound = false
    end
    if state.mouse_bound then
        mp.remove_key_binding("mouse-skip-action")
        state.mouse_bound = false
    end
end

local function get_chapter_label(title)
    if not title then return nil end
    local title_lower = title:lower()
    for _, category in ipairs(categories) do
        for _, keyword in ipairs(category.keywords) do
            if title_lower:find(keyword) or title:find(keyword) then
                return category.label
            end
        end
    end
    return nil
end

local function draw_button(label, remaining, is_hovering)
    local accent = is_hovering and "008CFB" or (label_colors[label] or "008CFB")
    local text = string.format("▶  SKIP %s  [%s] (%ds)", string.upper(label), opts.skip_key, remaining)
    local pill_alpha = is_hovering and "28" or "55"

    local ass = ""
    -- Glass pill backdrop
    ass = ass .. string.format(
        "{\\an5\\pos(1670,915)\\p1\\1c&H181210&\\1a&H%s&\\3c&H%s&\\3a&H66&\\bord2\\shad0}m -195 -28 l 195 -28 b 205 -28 205 -28 205 -18 l 205 18 b 205 28 205 28 195 28 l -195 28 b -205 28 -205 28 -205 18 l -205 -18 b -205 -28 -205 -28 -195 -28{\\p0}\n",
        pill_alpha, accent
    )
    -- Crisp label text
    ass = ass .. string.format(
        "{\\an5\\pos(1670,915)\\fnClear Sans Bold\\fs28\\b1\\bord1\\shad0\\1c&HF8F4F2&\\3c&H181210&}{\\1c&H%s&}▶ {\\1c&HF8F4F2&}%s",
        accent, text:sub(4)
    )
    overlay.data = ass
    overlay:update()
end

local function draw_feedback(label)
    local accent = label_colors[label] or "008CFB"
    overlay.data = string.format(
        "{\\an5\\pos(1670,915)\\fnClear Sans Bold\\fs28\\b1\\bord2\\shad1\\3c&H181210&\\1c&H%s&}▶ {\\1c&HF8F4F2&}SKIPPED %s",
        accent, string.upper(label)
    )
    overlay:update()
end

local function skip_action()
    state.is_skipping = true
    mp.command("no-osd add chapter 1")
    draw_feedback(state.active_label or "CHAPTER")
    unbind_all()

    if state.timer then state.timer:kill() end
    state.timer = mp.add_timeout(1.6, function()
        state.is_skipping = false
        clear_overlay()
    end)
end

local function check_mouse_hover()
    local mx, my = mp.get_mouse_pos()
    local osd_w, osd_h = mp.get_osd_size()
    if not osd_w or osd_w == 0 or not osd_h or osd_h == 0 then return false end
    local tx = mx * (1920 / osd_w)
    local ty = my * (1080 / osd_h)
    return (tx > 1460 and tx < 1880 and ty > 880 and ty < 950)
end

local function update_chapter_cache()
    state.cached_chapters = mp.get_property_native("chapter-list")
    state.is_skipping = false
    state.current_chapter_idx = -1
    unbind_all()
    clear_overlay()
end

local function on_tick()
    if not opts.enabled or state.is_skipping then return end

    local time = mp.get_property_number("time-pos")
    if not time or time < 0.5 then return end

    local current = mp.get_property_number("chapter")
    local list = state.cached_chapters
    if current == nil or not list or not list[current + 1] then
        if state.current_chapter_idx ~= -1 then
            state.current_chapter_idx = -1
            unbind_all()
            clear_overlay()
        end
        return
    end

    local label = get_chapter_label(list[current + 1].title)
    if label then
        if current ~= state.current_chapter_idx then
            state.current_chapter_idx = current
            state.remaining_seconds = opts.timeout
        end

        if not mp.get_property_bool("pause") then
            state.remaining_seconds = state.remaining_seconds - 0.1
        end

        if state.remaining_seconds > 0 then
            local hovering = check_mouse_hover()
            state.active_label = label
            draw_button(label, math.ceil(state.remaining_seconds), hovering)

            if hovering and not state.mouse_bound then
                mp.add_forced_key_binding("MBTN_LEFT", "mouse-skip-action", skip_action)
                state.mouse_bound = true
            elseif not hovering and state.mouse_bound then
                mp.remove_key_binding("mouse-skip-action")
                state.mouse_bound = false
            end

            if not state.key_bound then
                mp.add_forced_key_binding(opts.skip_key, "skip-intro-action", skip_action)
                state.key_bound = true
            end
        else
            unbind_all()
            clear_overlay()
        end
    else
        if state.current_chapter_idx ~= -1 then
            state.current_chapter_idx = -1
            unbind_all()
            clear_overlay()
        end
    end
end

mp.register_script_message("toggle-skip-intro", function()
    opts.enabled = not opts.enabled
    if not opts.enabled then
        unbind_all()
        clear_overlay()
    end
    mp.osd_message("Skip Intro Prompt: " .. (opts.enabled and "ON" or "OFF"))
end)

mp.add_periodic_timer(0.1, on_tick)
mp.register_event("file-loaded", update_chapter_cache)
mp.observe_property("chapter-list", "native", function()
    state.cached_chapters = mp.get_property_native("chapter-list")
end)
