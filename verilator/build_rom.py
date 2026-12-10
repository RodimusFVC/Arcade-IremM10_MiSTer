#!/usr/bin/env python3
"""Build the ioctl images an MRA would send, from MAME zips, using tools/gen_mra.py placement.
    build_rom.py <set> [<zip> ...] -> roms/<set>.idx0.bin, .idx1.bin, .dip.bin, .idx2.bin (SDRAM sets)   ($MS_ROMS overrides roms/)
    No zips given = <set>.zip + its parents from ../games/mame/. Zip->image is common/mra_image.py."""
import sys
from pathlib import Path
here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent / "tools"))
sys.path.insert(0, str(here / "common"))
import gen_mra as g
import mra_image as mi

core = g.Core()
games = core.parse_games()
name = sys.argv[1]
s = core.setup(games[name])
zips = sys.argv[2:] or mi.find_zips(name, games, here.parent / "games/mame")
img = mi.index0(s["seg0"], zips)
mi.write(here, name, img, s["cfg"], s["idle"])
if 2 in s["placed"]:
    img2 = mi.index0(s["placed"][2], zips)
    (mi.rom_dir(here) / f"{name}.idx2.bin").write_bytes(bytes(img2))
    print(f"{name}: index 2 {len(img2):#x} bytes")
prog = core.dsnd_program(games[name])              # index 5: the sound board program (M10 / M11 / M15 sets)
p5 = mi.rom_dir(here) / f"{name}.idx5.bin"
if prog:
    p5.write_bytes(bytes(prog))
    print(f"{name}: index 5 sound program {len(prog)} bytes")
elif p5.exists():
    p5.unlink()
print(f"{name}: {len(img):#x} bytes, idle {' '.join('%02X' % b for b in s['idle'])}")
