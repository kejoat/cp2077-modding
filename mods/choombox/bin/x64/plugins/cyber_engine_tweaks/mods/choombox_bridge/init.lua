-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Copyright (C) 2026 Johannes Skalla
--
-- Choombox bridge to RadioExt (optional; Choombox 0.3.18, issue #110; seek and
-- position 0.3.19, issue #112).
--
-- Choombox itself is redscript and needs no Cyber Engine Tweaks. RadioExt
-- (custom radio stations, a CET + RED4ext mod by keanuWheeze) keeps its
-- stations' songs in CET Lua, out of redscript's reach. This script connects
-- the two when both are installed:
--   - it reports RadioExt's stations, songs and the song that plays to
--     Choombox's redscript system `Choombox.CBXBridge`;
--   - it asks Choombox which song RadioExt should play next and puts that song
--     at the front of RadioExt's queue (so OFF songs never start and the modes
--     and VIP songs work);
--   - it carries out Choombox's requests: play a song now, switch to a station,
--     jump within the song that plays (0.3.19, issue #112);
--   - it reports where RadioExt is in that song, for Choombox's track bar
--     (0.3.19);
--   - it has RadioExt re-apply the game's radio volume to the song that plays
--     when that volume changes (0.3.32, issue #150).
-- Without Choombox's scripts, without RadioExt, or with Choombox's setting
-- "Control RadioExt stations" off it does nothing. It draws no window, adds no
-- hotkeys and writes no files. On anything unexpected it stops quietly (one
-- line in the CET console after three errors in a row) and RadioExt goes on as without it.
--
-- RadioExt has no public interface for other mods. This script reads and
-- changes the state of its station objects, as RadioExt 2.93 keeps it: the
-- mod table GetMod("radioExt") returns, `radioManager.radios` (index, path,
-- name, songs, currentSong, tick, shuffelBag, channels[-1], metadata.
-- streamInfo.isStream; 0.3.19: currentSong.length in seconds and tick, the
-- song's position in whole seconds, which `startNewSong` starts the file at)
-- and the methods `currentSongDone`, `startNewSong`,
-- `radioManager.managerV:switchToRadio` and (0.3.32)
-- `radioManager:updateVRadioVolume`. Every access is checked; a RadioExt
-- version that changes them only turns the bridge off. No RadioExt code is
-- copied here.

local VERSION = "0.3.32"
local API = 3

local POLL = 0.2          -- seconds between polls while in a game
local RETRY_MOD = 5.0     -- seconds between looks for RadioExt while it is missing
-- RadioExt starts at most one song per second on a channel (faster requests
-- are dropped by its audio wrapper), so a song switch waits this long after
-- the last song change.
local SWITCH_GAP = 1.15
local REQUEST_TTL = 5.0   -- a request that could not run by then is dropped
local MAX_ERRORS = 3

local s = {
    t = 0.0,
    nextPoll = 0.0,
    nextModLook = 0.0,
    mod = nil,
    errors = 0,
    pauseUntil = 0.0,
    stopped = false,
    -- per game session
    lastDial = nil,
    lastPath = "",
    changeAt = -100.0,
    expect = nil,
    lastFront = nil,
    lastStamp = nil,
    lastTick = nil,
    pending = nil,
    volume = nil,
}

local function resetSession()
    s.lastDial = nil
    s.lastPath = ""
    s.changeAt = -100.0
    s.expect = nil
    s.lastFront = nil
    s.lastStamp = nil
    s.lastTick = nil
    s.pending = nil
    s.volume = nil
end

-- RadioExt's mod table, or nil (looked up again every few seconds while missing).
local function radioExt()
    if s.mod then
        return s.mod
    end
    if s.t < s.nextModLook then
        return nil
    end
    s.nextModLook = s.t + RETRY_MOD
    local ok, m = pcall(GetMod, "radioExt")
    if ok and type(m) == "table" then
        s.mod = m
    end
    return s.mod
end

local function manager()
    local m = radioExt()
    if not m then
        return nil
    end
    local rm = m.radioManager
    if type(rm) ~= "table" or type(rm.radios) ~= "table" then
        return nil
    end
    return rm
end

local function bridge()
    local player = Game.GetPlayer()
    if not player then
        return nil
    end
    local container = Game.GetScriptableSystemsContainer()
    if not container then
        return nil
    end
    local b = container:Get("Choombox.CBXBridge")
    if b == nil or not IsDefined(b) then
        return nil
    end
    return b
end

local function isStation(r)
    return type(r) == "table" and type(r.index) == "number" and type(r.songs) == "table"
        and type(r.channels) == "table"
end

local function isStream(r)
    return type(r.metadata) == "table" and type(r.metadata.streamInfo) == "table"
        and r.metadata.streamInfo.isStream == true
end

local function stationByIndex(rm, index)
    for _, r in ipairs(rm.radios) do
        if isStation(r) and r.index == index then
            return r
        end
    end
    return nil
end

local function songByPath(r, path)
    for _, song in ipairs(r.songs) do
        if type(song) == "table" and song.path == path then
            return song
        end
    end
    return nil
end

-- File name without folder and extension (what RadioExt shows as the track).
local function titleOf(path)
    local name = path:match("([^\\/]+)$") or path
    return name:match("^(.+)%.[^%.]+$") or name
end

local function sendStations(b, rm)
    b:LuaBeginStations()
    for _, r in ipairs(rm.radios) do
        if isStation(r) then
            local stream = isStream(r)
            b:LuaAddStation(r.index, tostring(r.path or ""), tostring(r.name or r.path or ""), stream)
            if not stream then
                local songs = {}
                for _, song in ipairs(r.songs) do
                    if type(song) == "table" and type(song.path) == "string" then
                        songs[#songs + 1] = { path = song.path, title = titleOf(song.path) }
                    end
                end
                table.sort(songs, function(a, c) return a.title:lower() < c.title:lower() end)
                for _, song in ipairs(songs) do
                    b:LuaAddSong(r.index, song.path, song.title)
                end
            end
        end
    end
    b:LuaEndStations()
    -- A new bridge instance (new session): report what plays again.
    s.lastDial = nil
    s.lastFront = nil
end

-- The station the car radio or the Radioport plays through RadioExt.
local function heardStation(rm)
    for _, r in ipairs(rm.radios) do
        if isStation(r) and r.channels[-1] == true then
            return r
        end
    end
    return nil
end

-- Removes every queue entry of that song; returns the last one removed.
local function takeFromQueue(r, path)
    local bag = r.shuffelBag
    if type(bag) ~= "table" then
        return nil
    end
    local item = nil
    for i = #bag, 1, -1 do
        if type(bag[i]) == "table" and bag[i].path == path then
            item = table.remove(bag, i)
        end
    end
    return item
end

local function putFirst(r, path)
    local bag = r.shuffelBag
    if type(bag) ~= "table" then
        return false
    end
    local item = takeFromQueue(r, path)
    if not item then
        local song = songByPath(r, path)
        if not song or type(song.length) ~= "number" then
            return false
        end
        item = { path = song.path, length = song.length }
    end
    table.insert(bag, 1, item)
    return true
end

-- The vehicle V sits in, or nil. CET exposes the game's global script
-- functions on `Game` (documented form) and RadioExt 2.93 calls the bare
-- global; both are tried and a missing one never throws.
local function mountedVehicle(player)
    local fn = type(Game) == "table" and Game.GetMountedVehicle or nil
    if type(fn) ~= "function" then
        fn = GetMountedVehicle -- reading a missing global gives nil, no error
    end
    if type(fn) ~= "function" then
        return nil
    end
    local ok, vehicle = pcall(fn, player)
    if ok and vehicle ~= nil and IsDefined(vehicle) then
        return vehicle
    end
    return nil
end

-- 0.3.32 (issue #150): RadioExt reads the game's radio volume (car radio in a
-- vehicle, Radioport on foot) when it starts a song, and again only when the
-- game's own radio popup changes it. Choombox's menu replaces that popup, so a
-- change from there (or from anywhere else) reached a RadioExt song only at the
-- next song. The bridge watches the value and lets RadioExt apply it with its
-- own method. The rule (mirrored in tests/choombox_ref.py as volume_step):
-- nothing heard = forget; first value seen = remember only (RadioExt read it at
-- the start); a different value = apply.
local function volumeStep(last, now, heard)
    if not heard then
        return false, nil
    end
    if now == nil then
        return false, last
    end
    if last == nil then
        return false, now
    end
    return last ~= now, now
end

-- The setting RadioExt uses ("CarRadioVolume" while V sits in a vehicle, else
-- "RadioportVolume") and its value; value nil when it cannot be read.
local function radioVolume(player)
    local name = mountedVehicle(player) and "CarRadioVolume" or "RadioportVolume"
    local ok, value = pcall(function()
        local settings = Game.GetSettingsSystem()
        if not settings then
            return nil
        end
        local var = settings:GetVar("/audio/volume", name)
        if not var then
            return nil
        end
        return var:GetValue()
    end)
    if ok and type(value) == "number" then
        return name, math.floor(value)
    end
    return name, nil
end

local function followVolume(b, rm, heard)
    local player = Game.GetPlayer()
    local name, value = nil, nil
    if heard and player then
        name, value = radioVolume(player)
    end
    local key = value ~= nil and (name .. "=" .. tostring(value)) or nil
    local apply, keep = volumeStep(s.volume, key, heard ~= nil)
    s.volume = keep
    if apply and type(rm.updateVRadioVolume) == "function" then
        rm:updateVRadioVolume()
        b:LuaVolume(name, value)
    end
end

-- The way RadioExt's own station list starts one of its stations.
local function switchTo(rm, r)
    local player = Game.GetPlayer()
    if not player then
        return
    end
    if mountedVehicle(player) then
        local mv = rm.managerV
        if type(mv) == "table" and type(mv.switchToRadio) == "function" then
            mv:switchToRadio(r)
        end
    end
    player:GetQuickSlotsManager():SendRadioEvent(true, true, r.index)
end

-- 0.3.19 (issue #112): jump within the song that plays. RadioExt starts a
-- song file at `tick` seconds (that is how it tunes in mid-song), so the
-- song is restarted there. Only while the car radio or Radioport plays that
-- very song; a song that moved on in the meantime is left alone.
local function seek(r, req)
    if isStream(r) or r.channels[-1] ~= true or type(r.currentSong) ~= "table"
        or r.currentSong.path ~= req.path or type(r.currentSong.length) ~= "number" then
        return
    end
    if type(r.currentSongDone) ~= "function" or type(r.startNewSong) ~= "function" then
        return
    end
    r.tick = math.max(0, math.min(req.seek, math.floor(r.currentSong.length) - 1))
    r:currentSongDone()
    r:startNewSong()
    s.changeAt = s.t
    s.lastTick = nil
end

-- Runs a request: "<dial>|<path>" (path empty = only switch the station),
-- "<dial>|<path>|<seconds>" = seek.
local function apply(rm, req)
    local r = stationByIndex(rm, req.dial)
    if not r then
        return
    end
    if req.seek then
        seek(r, req)
        return
    end
    if req.path ~= "" and not isStream(r) then
        local song = songByPath(r, req.path)
        if song and type(song.length) == "number" then
            takeFromQueue(r, song.path)
            r.currentSong = song
            r.tick = 0
            if type(r.currentSongDone) == "function" and type(r.startNewSong) == "function" then
                r:currentSongDone()
                r:startNewSong()
            end
        end
    end
    if r.channels[-1] ~= true then
        switchTo(rm, r)
    end
    if type(r.currentSong) == "table" then
        s.expect = { dial = r.index, path = tostring(r.currentSong.path) }
    end
    s.changeAt = s.t
end

local function poll()
    local b = bridge()
    if not b then
        resetSession()
        return
    end
    local rm = manager()
    if not rm then
        return
    end
    if b:LuaPing(API, VERSION) ~= API then
        return
    end
    if b:LuaNeedsStations() then
        sendStations(b, rm)
    end

    -- What plays.
    local heard = heardStation(rm)
    local dial, path = -1, ""
    if heard and type(heard.currentSong) == "table" and type(heard.currentSong.path) == "string" then
        dial, path = heard.index, heard.currentSong.path
    end
    if dial ~= s.lastDial or path ~= s.lastPath then
        local natural = dial >= 0 and dial == s.lastDial
        if s.expect and s.expect.dial == dial and s.expect.path == path then
            natural = false
            s.expect = nil
        end
        s.lastDial, s.lastPath = dial, path
        s.changeAt = s.t
        s.lastFront = nil
        s.lastTick = nil
        b:LuaNowPlaying(dial, path, natural)
    end

    -- 0.3.32 (issue #150): a changed radio volume reaches the song that plays.
    followVolume(b, rm, heard)

    -- 0.3.19 (issue #112): where RadioExt is in that song (its own clock,
    -- whole seconds), on every change.
    if dial >= 0 and not isStream(heard) and type(heard.tick) == "number"
        and type(heard.currentSong.length) == "number" then
        local tick = math.floor(heard.tick)
        if tick ~= s.lastTick then
            s.lastTick = tick
            b:LuaPosition(dial, path, tick, heard.currentSong.length)
        end
    end

    -- Choombox's pick for RadioExt's next song on that station.
    if heard and not isStream(heard) and type(heard.shuffelBag) == "table" then
        local first = heard.shuffelBag[1]
        local front = (type(first) == "table" and type(first.path) == "string") and first.path or ""
        local stamp = b:LuaPlanStamp()
        if front ~= s.lastFront or stamp ~= s.lastStamp then
            local want = b:LuaPlanNext(dial, path, front)
            if type(want) == "string" and want ~= "" and want ~= front and putFirst(heard, want) then
                front = want
            end
            s.lastFront, s.lastStamp = front, stamp
        end
    end

    -- Requests: play a song now, switch to a station.
    local req = b:LuaTakeRequest()
    if req == "cancel" then
        -- 0.3.26 (issue #124): STOP or a switch to a game station: nothing queued may run later.
        s.pending = nil
    elseif type(req) == "string" and req ~= "" then
        local d, p = req:match("^(%-?%d+)|(.*)$")
        if d then
            -- 0.3.19: a third part is a seek target (paths never hold "|").
            local path, sec = p:match("^(.*)|(%d+)$")
            s.pending = { dial = tonumber(d), path = path or p, seek = tonumber(sec), at = s.t }
        end
    end
    if s.pending then
        if s.t - s.pending.at > REQUEST_TTL then
            s.pending = nil
        elseif s.t - s.changeAt >= SWITCH_GAP then
            local req2 = s.pending
            s.pending = nil
            apply(rm, req2)
        end
    end
end

registerForEvent("onUpdate", function(delta)
    if s.stopped then
        return
    end
    s.t = s.t + (tonumber(delta) or 0)
    if s.t < s.nextPoll or s.t < s.pauseUntil then
        return
    end
    s.nextPoll = s.t + POLL
    local ok, err = pcall(poll)
    if ok then
        -- Only errors in a row count: a stray one (loading screen, save load) is forgotten.
        s.errors = 0
    else
        s.errors = s.errors + 1
        resetSession()
        if s.errors >= MAX_ERRORS then
            s.stopped = true
            print("[Choombox bridge] RadioExt is not as expected, the bridge is off for this game run: " .. tostring(err))
        else
            s.pauseUntil = s.t + 10.0
        end
    end
end)

return { version = VERSION }
