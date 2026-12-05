-- lang-learner-noforced.lua
--
-- Companion to mpv-lang-learner. Standalone: it does not read, require or
-- modify lang-learner. Drop it next to lang-learner in your scripts folder.
--
-- Whenever the active subtitle track is a "forced" track (container flag, or
-- a title containing a word from `forced_words`), this script swaps it for a
-- non-forced track in the SAME language. That covers lang-learner's `b`
-- (toggle) and `B` (cycle known languages) keys, plus mpv's own j/J.
--
-- If a language has no non-forced track, the forced one is left alone so
-- you are never locked out of a language.
--
-- Optional config: script-opts/lang-learner-noforced.conf
--   forced_words=forced            comma-separated title substrings that count
--                                  as forced even if the flag is not set;
--                                  empty value disables the title check
--   avoid_titles=                  extra title substrings to avoid
--                                  (e.g. commentary,signs)
--   prefer=first                   first | last: which track to use when
--                                  several non-forced tracks share a language

local options = require 'mp.options'

local o = {
    forced_words = "forced",
    avoid_titles = "",
    prefer = "first",
}
options.read_options(o, "lang-learner-noforced")

local function split(s)
    local out = {}
    for w in string.gmatch(s or "", "[^,]+") do
        w = w:gsub("^%s+", ""):gsub("%s+$", ""):lower()
        if w ~= "" then out[#out + 1] = w end
    end
    return out
end

local forced_words = split(o.forced_words)
local avoid_titles = split(o.avoid_titles)

local function title_has(track, words)
    local title = (track.title or ""):lower()
    for _, w in ipairs(words) do
        if title:find(w, 1, true) then return true end
    end
    return false
end

local function is_forced(track)
    return track.forced == true or title_has(track, forced_words)
end

local function is_avoided(track)
    return is_forced(track) or title_has(track, avoid_titles)
end

local function sub_tracks()
    local list = {}
    for _, tr in ipairs(mp.get_property_native("track-list") or {}) do
        if tr.type == "sub" then list[#list + 1] = tr end
    end
    return list
end

-- Best non-forced replacement for `cur`, same language. Falls back to a
-- merely "avoided" (e.g. commentary) track only if nothing cleaner exists,
-- and never returns a forced track.
local function find_replacement(cur, list)
    if not cur.lang then return nil end

    local clean, acceptable = {}, {}
    for _, tr in ipairs(list) do
        if tr.id ~= cur.id and tr.lang == cur.lang and not is_forced(tr) then
            acceptable[#acceptable + 1] = tr
            if not is_avoided(tr) then clean[#clean + 1] = tr end
        end
    end

    local pool = (#clean > 0) and clean or acceptable
    if #pool == 0 then return nil end
    return (o.prefer == "last") and pool[#pool] or pool[1]
end

local warned = {}

local function check()
    local list = sub_tracks()
    local cur
    for _, tr in ipairs(list) do
        if tr.selected then cur = tr; break end
    end
    if not cur or not is_forced(cur) then return end

    local rep = find_replacement(cur, list)
    if rep then
        mp.set_property_number("sid", rep.id)
        mp.msg.info(string.format("forced sub #%d (%s) -> #%d",
            cur.id, cur.lang or "?", rep.id))
    elseif not warned[cur.id] then
        warned[cur.id] = true
        mp.osd_message("Only a forced sub track for: " .. (cur.lang or "unknown"))
    end
end

mp.observe_property("sid", "native", function() check() end)
mp.register_event("file-loaded", function()
    warned = {}
    check()
end)
