#!/usr/bin/env python3
"""Generate MRAs for the IremM10 core straight from MAME source. Engine: RodimusCoresMaster_MiSTer/tools/mra_lib.py
(its docstring has the release layout, the ioctl index map and the game-ID block).

Usage:
    gen_mra.py <releases_dir> [set ...]      (no sets: every supported set)
    gen_mra.py --check                       every GAME() in DRIVERS accounted for, every ROM_START parsed
    gen_mra.py --rom-budget                  index-0 block-RAM footprint vs max-game packing (passaudit 5c)

Boards (variant byte = game-ID byte 0; 0 = test card):
    1 M10 (m10 / init_ipminvad)      ipminvad, ipminvad1
    2 M11 (m11 / init_ipminvad)      ipminvad2
    3 M11 (m11 / init_andromed)      andromed, skychut
    4 M15 (m15 / empty_init)         headoni, spacbeam, greenber
    5 M27 Red Alert (+ UE-17B voice) redalert
    6 M27 WW III (M-37B sound)       ww3
    7 M27 Panther (M-37B sound)      panther
    8 M27 Demoneye-X (proto sound)   demoneye

Index 0 = the dispatcher's Shared ROM blocks, constant across sets (so the dispatcher needs no per-set bases):
    0x0000-0xBFFF  packed store (largest set: redalert, 46 KB)
        maincpu      0x0000 +0x7000  CPU address - 0x1000 (M10 / M11 / M15) or - 0x5000 (M27); the 0xFC00 vector
                                      reload is not stored (the board mirrors 0xFC00-0xFFFF onto 0x1C00-0x1FFF)
        audiocpu     0x7000 +0x2000  CPU address - 0x7000 (M-37B) or - 0x2000 (Demoneye-X)
        voice        0x7800 +0x4000  8085 voice program (redalert)
        user1        0xB800 +0x0200  Demoneye-X unknown PROM
    0xC000 +0x0200  proms   (ROM_PARALLEL: M27 colour PROM, read every pixel)
    0xD000 +0x0800  tiles   (ROM_PARALLEL: M10 / M11 character generator, read at pixel rate)
"""
import sys
sys.path.insert(0, "/Work/Projects/RodimusCoresMaster_MiSTer/tools")
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import mra_lib
import dsnd_m10
import dsnd_m37b


class Core(mra_lib.Core):
    RBF = "IremM10"
    ART_INDEX = 6                                  # index 5 = the sound board program (tools/dsnd_m10.py)
    DRIVERS = ["m10.cpp", "redalert.cpp"]
    MACRO_HEADERS = []
    CLK_HZ, FRAME_HZ = 50_000_000, 50_000_000 / 8 / (360 * 281)   # set by hiscore_xml() per board (CLK_SYS switches)
    BOARD_CLOCK = {1: (50.0e6, 360 * 281), 2: (46.92e6, 372 * 262), 3: (46.92e6, 372 * 262), 4: (46.92e6, 372 * 262),
                   5: (50.0e6, 400 * 260), 6: (50.0e6, 400 * 260), 7: (50.0e6, 400 * 260), 8: (50.0e6, 400 * 260)}
    ART_NATIVE = (256, 240)
    ART_NATIVE_BY = {"redalert.zip": (256, 240), "panther.zip": (256, 240)}
    REGIONS = {
        "maincpu":              (0x0000, 0x7000),
        "soundboard:audiocpu":  (0x7000, 0x2000),
        "soundboard:voice":     (0x7800, 0x4000),
        "user1":                (0xB800, 0x0200),
        "proms":                (0xC000, 0x0200),
        "tiles":                (0xD000, 0x0800),
    }
    ROM_PARALLEL = {
        "proms": "M27 video colour PROM lookup every pixel, same clock as the main / audio / voice CPU fetches",
        "tiles": "M10 / M11 video character generator fetch at pixel rate, same clock as the main CPU fetch",
    }
    SUPPORTED = {
        ("m10", "init_ipminvad"): 1,
        ("m11", "init_ipminvad"): 2,
        ("m11", "init_andromed"): 3,
        ("m15", "empty_init"): 4,
        ("redalert", "empty_init"): 5,
        ("ww3", "empty_init"): 6,
        ("panther", "empty_init"): 7,
        ("demoneye", "empty_init"): 8,
    }
    WORKING_HERE = {"demoneye"}
    def hiscore_xml(self, g):
        """START_WAIT counts CLK_SYS, which pll_switch sets per board: clock and frame rate of this set's board"""
        clk, px = self.BOARD_CLOCK[self.variant_byte(self.variant(g))]
        self.CLK_HZ, self.FRAME_HZ = clk, clk / 8 / px
        return super().hiscore_xml(g)

    def dsnd_program(self, g):
        """M10 / M11 / M15: the sound board circuits; M27 (not Demoneye-X): the M-37B analog half (dsnd_engine programs)"""
        v = self.variant_byte(self.variant(g))
        return dsnd_m10.build(v) if v in (1, 2, 3, 4) else dsnd_m37b.build(v) if v in (5, 6, 7) else None

    FILE_NAME = {"greenber": "Green Beret (Irem)",   # Konami's Green Beret (Konami82) and Gremlin's Head On
                 "headoni": "Head On (Irem)"}         # (SegaVICDual) ship the same titles
    PORTS = [("INPUTS", "P1", "KEY1"), ("P2", "KEY2"), ("DSW",), ("FAKE", "COIN"), ("CAB",), ("SPARE",)]
    # last boot-time write to the hiscore.dat ranges, MAME write taps, 30 s, no inputs (2026-12-09): frame 0; skychut's
    # video RAM range (0x406D, reached through the m10 board's hs_access steering) is drawn in frames 1 and 3
    HISCORE_INIT_FRAME = {"ipminvad": 0, "headoni": 0, "spacbeam": 0, "redalert": 0, "demoneye": 0, "skychut": 3}
    FOUR_PLAYERS = True
    PORT_SLOTS = 6

    M27 = ("redalert", "ww3", "panther", "demoneye")

    def pre_place(self, segs, g, variant):
        m27 = g["machine"] in self.M27
        out = []
        for s in segs:
            r = s["region"]
            if r == "maincpu":
                if not m27 and s["dst"] >= 0xFC00:
                    continue
                s = dict(s, dst=s["dst"] - (0x5000 if m27 else 0x1000))
            elif r == "soundboard:audiocpu":
                s = dict(s, dst=s["dst"] - (0x2000 if g["machine"] == "demoneye" else 0x7000))
            out.append(s)
        return out


if __name__ == "__main__":
    Core().main(sys.argv)
