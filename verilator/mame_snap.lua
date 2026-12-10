-- Copyright (C) 2026 Rodimus
-- MAME reference frames for the sim: the raw (unrotated) screen pixels at the frames in SNAP_FRAMES (env, comma
-- separated) -> SNAP_DIR (env) as <set>_m<frame>.ppm, then exit. The notifier subscription stays referenced in a
-- global (SNAP_SUB): when it is garbage collected the callback silently stops.
--   SNAP_FRAMES=100,200 SNAP_DIR=<out> /CybertronMD/Mame/mame <set> -rompath ../games/mame -video none -sound none
--     -nothrottle -seconds_to_run <last frame / 60 + 2> -autoboot_script mame_snap.lua
--     -cfg_directory <scratch>/cfg -nvram_directory <scratch>/nv
-- PRESS="<port tag>:<field name>@<frame>,..." holds a field for 4 frames, e.g. PRESS=":FAKE:Coin 1@400,:INPUTS:1 Player Start@450"
local want, last = {}, 0
for f in string.gmatch(os.getenv("SNAP_FRAMES") or "100", "%d+") do want[tonumber(f)] = true; last = math.max(last, tonumber(f)) end
local dir = os.getenv("SNAP_DIR") or "."
local press = {}
for tag, name, f in string.gmatch(os.getenv("PRESS") or "", "([^,:]*:[^:,]+):([^@,]+)@(%d+)") do
    press[#press + 1] = { port = tag, field = name, at = tonumber(f) }
end
local n = 0
SNAP_SUB = emu.add_machine_frame_notifier(function()
    n = n + 1
    for _, p in ipairs(press) do
        if n == p.at or n == p.at + 4 then
            manager.machine.ioport.ports[p.port].fields[p.field]:set_value(n == p.at and 1 or 0)
        end
    end
    if want[n] then
        local scr = manager.machine.screens:at(1)
        local px, w, h = scr:pixels()
        local f = io.open(string.format("%s/%s_m%04d.ppm", dir, emu.romname(), n), "wb")
        f:write(string.format("P6\n%d %d\n255\n", w, h))
        local t = {}
        for i = 0, w * h - 1 do
            local b, g, r = string.byte(px, i * 4 + 1, i * 4 + 3)   -- little-endian ARGB: B G R A
            t[#t + 1] = string.char(r, g, b)
            if #t == 4096 then f:write(table.concat(t)); t = {} end
        end
        f:write(table.concat(t)); f:close()
    end
    if n >= last then manager.machine:exit() end
end)
