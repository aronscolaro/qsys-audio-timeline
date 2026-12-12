-- Run from the plugin directory with Lua 5.3 and dkjson on LUA_PATH.
local json = require("dkjson")
local plugin = "Audio Timeline.qplug"
local files = {
    intro = "Audio/Show/Intro & Theme.wav",
    middle = "Audio/Show/Ambience.mp3",
    ending = "Audio/Show/Outro.flac"
}

local function assertEqual(actual, expected, label)
    assert(actual == expected, (label or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local function assertNear(actual, expected, tolerance)
    assert(math.abs(actual - expected) <= tolerance, ("expected %.3f ± %.3f, got %.3f"):format(expected, tolerance, actual))
end

local function assertContains(text, fragment)
    assert(text:find(fragment, 1, true), "Expected '" .. text .. "' to contain '" .. fragment .. "'")
end

local function temporaryMedia()
    local wav, flac = os.tmpname(), os.tmpname()
    local rate, samples = 8000, {}
    for frame = 1, rate * 2 do
        samples[frame] = string.pack("<i2", math.floor(30000 * math.sin(frame / 9) * math.abs(math.sin(frame / 1000))))
    end
    local pcm = table.concat(samples)
    local format = string.pack("<I2I2I4I4I2I2", 1, 1, rate, rate * 2, 2, 16)
    local file = assert(io.open(wav, "wb"))
    file:write("RIFF", string.pack("<I4", 36 + #pcm), "WAVEfmt ", string.pack("<I4", #format), format,
               "data", string.pack("<I4", #pcm), pcm)
    file:close()
    file = assert(io.open(flac, "wb"))
    file:write("fLaC", string.char(128, 0, 0, 34), string.rep("\0", 10),
               string.pack(">I8", (48000 << 44) | (15 << 36) | 192000), string.rep("\0", 16))
    file:close()
    return { [files.intro] = wav, [files.ending] = flac }, function() os.remove(wav); os.remove(flac) end
end

local function simulator(media, options)
    local data = options or {}
    local sim = { now = 0, events = {}, timers = {}, files = { "Intro & Theme.wav", "Ambience.mp3", "Outro.flac" } }
    local realPlayer = { path = "", offset = 0, endAt = -1, readyAt = 0 }
    local lengths = { [files.intro] = 2, [files.middle] = 3, [files.ending] = 4 }
    local function record(action, value)
        sim.events[#sim.events + 1] = { action = action, value = value, time = sim.now }
    end
    local function setFile(value)
        realPlayer.path = value
        realPlayer.offset = 0
        realPlayer.endAt = -1
        realPlayer.readyAt = sim.now + (data.loadTime or 0.075)
        record("file", value)
    end
    local function setOffset(value)
        if data.dedupeLocation and realPlayer.lastLocation == value then return end
        realPlayer.lastLocation = value
        realPlayer.offset = value
        if sim.now < realPlayer.endAt then realPlayer.endAt = sim.now + (lengths[realPlayer.path] or 0) - value end
        record("seek", value)
    end
    local function start()
        if data.failStart then return end
        if lengths[realPlayer.path] then realPlayer.endAt = sim.now + lengths[realPlayer.path] - realPlayer.offset end
        record("play", realPlayer.offset)
    end
    local function stop()
        realPlayer.endAt = -1
        realPlayer.offset = 0
        record("stop", nil)
    end
    local function prop(key, getter, setter)
        return setmetatable({}, {
            __index = function(_, name) if name == key then return getter() end end,
            __newindex = function(_, name, value)
                assert(name == key and setter, "Unexpected player write: " .. name)
                setter(value)
            end
        })
    end

    local component = {
        filename = prop("String", function() return realPlayer.path end, setFile),
        location = prop("Value", function() return realPlayer.offset end, setOffset),
        ["play.trigger"] = { Trigger = start },
        stop_trigger = { Trigger = stop },
        play_state_trigger = { Trigger = function() error("The state output cannot start the player") end },
        all_files = prop("Strings", function() return not data.noArray and sim.files or nil end),
        root = { String = "Audio/Show" },
        playing = prop("Boolean", function() return sim.now < realPlayer.endAt end),
        status = prop("Value", function() return lengths[realPlayer.path] and sim.now >= realPlayer.readyAt and 0 or 4 end)
    }
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.Timer = { Now = function() return sim.now end, New = function()
        local timer = {
            Start = function(self, interval) self.interval, self.due = interval, sim.now + interval end,
            Stop = function(self) self.due = nil end
        }
        sim.timers[#sim.timers + 1] = timer
        return timer
    end }
    env.Component = {
        GetComponents = function()
            return { { Name = "Music Player", Type = "audio_file_player" }, { Name = "Room Gain", Type = "gain" } }
        end,
        GetControls = function(name)
            assertEqual(name, "Music Player")
            local controls = {}
            for key in pairs(component) do
                local readOnly = key == "playing" or key == "play_state_trigger" or key == "status" or key == "all_files"
                controls[#controls + 1] = { Name = key, Direction = readOnly and "Read Only" or "Read/Write" }
            end
            return controls
        end,
        New = function(name) assertEqual(name, "Music Player"); return component end
    }
    env.dir = { get = function(path)
        if path == "media/Audio/Show" then
            return { { type = "file", name = "Intro & Theme.wav" }, { type = "file", name = "Outro.flac" },
                     { type = "directory", name = "More" }, { type = "file", name = "Notes.txt" } }
        elseif path == "media/Audio/Show/More" then
            return { { type = "file", name = "Another Song.MP3" } }
        end
    end }
    env.io = { open = function(path, mode)
        local localPath = media[path:match("^media/(.+)$")]
        return localPath and io.open(localPath, mode) or nil
    end }
    env.Crypto = { Base64Encode = function(svg) sim.svg = svg; return "U1ZH" end }
    env.require = function(module)
        assertEqual(module, "rapidjson")
        return { encode = json.encode, decode = json.decode, array = function() return setmetatable({}, { __jsontype = "array" }) end }
    end

    assert(loadfile(plugin, "t", env))()
    env.Properties = { page_index = { Value = 1 } }
    for _, property in ipairs(env.GetProperties()) do env.Properties[property.Name] = property end
    if data.wired then env.Properties["Player Connection"].Value = "Control Pins" end
    env.Properties["Media Folder"].Value = "Audio/Show"
    env.Controls = {}
    for _, definition in ipairs(env.GetControls(env.Properties)) do
        assert(not env.Controls[definition.Name], "Duplicate control: " .. definition.Name)
        if definition.ControlType == "Knob" then assert(definition.ControlUnit and definition.Max > definition.Min) end
        env.Controls[definition.Name] = { String = "", Value = 0, Position = 0, Boolean = false, Choices = {},
            Trigger = function(control) if control.EventHandler then control.EventHandler(control) end end }
    end
    for index, page in ipairs(env.GetPages()) do
        env.Properties.page_index.Value = index
        local layout, graphics = env.GetControlLayout(env.Properties)
        assert(page.name and #graphics > 0)
        for name in pairs(layout) do assert(env.Controls[name], "Layout references unknown control: " .. name) end
    end
    if data.stored then env.Controls.SequenceData.String = data.stored end
    if data.wired then
        env.Controls.PlayerFile = component.filename
        env.Controls.PlayerLocation = component.location
        env.Controls.PlayerPlay.Trigger, env.Controls.PlayerStop.Trigger = start, stop
        env.Controls.PlayerFiles.Strings = { files.intro, files.ending }
    end
    assert(loadfile(plugin, "t", env))()
    sim.controls = env.Controls

    function sim.advance(seconds)
        local finish = sim.now + seconds
        while true do
            local nextTimer
            for _, timer in ipairs(sim.timers) do
                if timer.due and timer.due <= finish and (not nextTimer or timer.due < nextTimer.due) then nextTimer = timer end
            end
            if not nextTimer then break end
            sim.now = nextTimer.due
            nextTimer.due = nextTimer.due + nextTimer.interval
            nextTimer.EventHandler(nextTimer)
        end
        sim.now = finish
    end

    function sim.change(name, key, value)
        local control = sim.controls[name]
        control[key] = value
        if control.EventHandler then control.EventHandler(control) end
    end

    function sim.press(name) sim.controls[name]:Trigger() end

    function sim.findEvents(action)
        local matched = {}
        for _, event in ipairs(sim.events) do if event.action == action then matched[#matched + 1] = event end end
        return matched
    end

    function sim.add(path, startAt, offset, duration)
        sim.controls.Files.String = path
        sim.press("AddClip")
        if startAt then sim.controls.ClipStart.String = startAt end
        if offset then sim.controls.ClipOffset.String = offset end
        if duration then sim.controls.ClipDuration.String = duration end
        sim.press("ApplyClip")
    end

    function sim.sequence() return json.decode(sim.controls.SequenceData.String).clips end
    return sim
end

local media, cleanup = temporaryMedia()
local passed = 0
local function test(name, fn)
    local ok, failure = xpcall(fn, debug.traceback)
    if not ok then cleanup(); error(name .. "\n" .. failure, 0) end
    print("PASS  " .. name)
    passed = passed + 1
end

test("library discovery, filtering, WAV duration and real waveform", function()
    local sim = simulator(media)
    assertEqual(sim.controls.Player.String, "Music Player")
    assertEqual(#sim.controls.Files.Choices, 3)
    sim.change("Filter", "String", "intro &")
    assertEqual(#sim.controls.Files.Choices, 1)
    sim.add(files.intro)
    assertEqual(sim.sequence()[1].duration, 2000)
    sim.advance(0.3)
    assertContains(sim.svg, "Intro &amp; Theme.wav")
    assertContains(sim.svg, 'stroke-width="1.4"')
end)

test("fallback directory scan includes subfolders and supported audio types", function()
    local sim = simulator(media, { noArray = true })
    assertEqual(#sim.controls.Files.Choices, 3)
    assertEqual(sim.controls.Files.Choices[2], "Audio/Show/More/Another Song.MP3")
end)

test("clip editing validates overlap, media boundaries and manual durations", function()
    local sim = simulator(media)
    sim.add(files.intro, "00:00", "00:00.250", "1.5")
    assertEqual(sim.sequence()[1].offset, 250)
    local original = sim.controls.SequenceData.String
    sim.add(files.ending, "1", "0", "1")
    assertEqual(sim.controls.SequenceData.String, original)
    assertContains(sim.controls.Status.String, "cannot overlap")
    sim.add(files.ending, "2", "1", "4")
    assertEqual(sim.controls.SequenceData.String, original)
    assertContains(sim.controls.Status.String, "file's duration")
    sim.add(files.middle, "2")
    assertEqual(sim.controls.SequenceData.String, original)
    assertContains(sim.controls.Status.String, "Enter a start")
    sim.controls.ClipDuration.String = "1"
    sim.press("ApplyClip")
    assertEqual(#sim.sequence(), 2)
    sim.press("RemoveClip")
    assertEqual(#sim.sequence(), 1)
end)

test("transport waits for file readiness, seeks in place, pauses and resumes", function()
    local sim = simulator(media)
    sim.add(files.intro, "0", "0.25", "1.5")
    sim.add(files.ending, "3", "1", "1.5")
    sim.press("Play")
    sim.advance(0.06)
    assertEqual(#sim.findEvents("play"), 0)
    sim.advance(0.15)
    assertEqual(sim.findEvents("file")[1].value, files.intro)
    assertNear(sim.findEvents("play")[1].value, 0.25, 0.001)
    sim.controls.SeekText.String = "00:00.700"
    sim.press("Seek")
    assertEqual(#sim.findEvents("play"), 1)
    assertNear(sim.findEvents("seek")[2].value, 0.95, 0.001)
    sim.press("Pause")
    assertEqual(sim.controls.Playing.Boolean, false)
    assertContains(sim.controls.Status.String, "Paused at 00:00.700")
    sim.advance(0.35)
    assertNear(sim.controls.PositionSeconds.Value, 0.7, 0.001)
    sim.press("Play")
    sim.advance(0.20)
    assertNear(sim.findEvents("play")[2].value, 0.95, 0.001)
    sim.advance(1.2)
    assertContains(sim.controls.Status.String, "waiting for the next clip")
    assertEqual(#sim.findEvents("play"), 2)
    sim.advance(1.5)
    assertEqual(sim.findEvents("file")[3].value, files.ending)
    assertNear(sim.findEvents("play")[3].value, 1.1, 0.11)
    sim.advance(2)
    assertEqual(sim.controls.Status.String, "Sequence complete")
    assertNear(sim.controls.PositionSeconds.Value, 4.5, 0.001)
    sim.press("Stop")
    assertEqual(sim.controls.PositionSeconds.Value, 0)
end)

test("live replacement re-cues active file and canceling a scrub cannot restart audio", function()
    local sim = simulator(media)
    sim.add(files.intro, "0", "0", "1.8")
    sim.press("Play")
    sim.advance(0.32)
    sim.controls.ClipFile.String = files.ending
    sim.press("ApplyClip")
    sim.advance(0.20)
    assertEqual(sim.sequence()[1].file, files.ending)
    assertEqual(sim.findEvents("file")[2].value, files.ending)
    assertEqual(#sim.findEvents("play"), 2)
    sim.change("Scrub", "Position", 0.02)
    sim.press("Stop")
    sim.advance(1)
    assertEqual(#sim.findEvents("play"), 2)
    assertEqual(sim.controls.PositionSeconds.Value, 0)
end)

test("missing file is skipped and the following cue still plays", function()
    local sim = simulator(media)
    sim.add(files.intro, "0", "0", "1")
    sim.add(files.ending, "1.5", "0", "1")
    sim.files = { "Outro.flac" }
    sim.press("Refresh")
    sim.press("Play")
    assertContains(sim.controls.Status.String, "File unavailable")
    sim.advance(2)
    assertEqual(#sim.findEvents("play"), 1)
    assertEqual(sim.findEvents("file")[1].value, files.ending)
end)

test("a player that fails to start releases the cue and completes the sequence", function()
    local sim = simulator(media, { failStart = true })
    sim.add(files.intro, "0", "0", "1.8")
    sim.press("Play")
    sim.advance(1.35)
    assertContains(sim.controls.Status.String, "Audio Player did not start")
    assertEqual(#sim.findEvents("stop"), 1)
    sim.advance(1)
    assertEqual(sim.controls.Playing.Boolean, false)
    assertNear(sim.controls.PositionSeconds.Value, 1.8, 0.001)
end)

test("restart restores a project and invalid backups leave it intact", function()
    local sim = simulator(media)
    sim.add(files.ending, "2:08.250", "0", "2")
    local stored = sim.controls.SequenceData.String
    local restored = simulator(media, { stored = stored })
    assertEqual(restored.controls.ClipStart.String, "02:08.250")
    assertEqual(#restored.findEvents("play"), 0)
    restored.press("CopySequence")
    local backup = restored.controls.BackupJson.String
    restored.controls.BackupJson.String = '{"schema": 1, "clips": [{"id":1,"file":"Audio/../x.wav","start":0,"offset":0,"duration":1000}]}'
    restored.press("RestoreSequence")
    assertEqual(restored.controls.SequenceData.String, stored)
    assertContains(restored.controls.BackupStatus.String, "valid audio path")
    restored.press("RemoveClip")
    assertEqual(#restored.sequence(), 0)
    restored.controls.BackupJson.String = backup
    restored.press("RestoreSequence")
    assertEqual(restored.sequence()[1].start, 128250)
    restored.change("SequenceData", "String", "")
    restored.press("CopySequence")
    assertEqual(#json.decode(restored.controls.BackupJson.String).clips, 0)
end)

test("control-pin mode writes File Name, Location, Play and Stop in order", function()
    local sim = simulator(media, { wired = true })
    assertEqual(sim.controls.Player.String, "Wired Audio Player")
    assertEqual(#sim.controls.Files.Choices, 2)
    sim.add(files.intro, "0", "0.5", "1")
    sim.press("Play")
    sim.advance(0.12)
    assertEqual(sim.events[1].action, "stop")
    assertEqual(sim.events[2].action, "file")
    assertEqual(sim.events[3].action, "seek")
    assertNear(sim.events[3].value, 0.5, 0.001)
    assertEqual(sim.events[4].action, "play")
    sim.press("Stop")
    assertEqual(sim.events[5].action, "stop")
end)

test("replaying a cue forces a repeated Location value through the control pin", function()
    local sim = simulator(media, { wired = true, dedupeLocation = true })
    sim.add(files.intro, "0", "0.5", "1")
    sim.press("Play")
    sim.advance(0.25)
    sim.press("Stop")
    sim.press("Play")
    sim.advance(0.25)
    assertEqual(#sim.findEvents("play"), 2)
    assertNear(sim.findEvents("play")[2].value, 0.5, 0.001)
end)

cleanup()
print(("%d simulation cases passed"):format(passed))
