"""IremM10 M-37B analog sound program for the dsnd_engine (Red Alert, WW III, Panther; MRA index 5).
Copyright (C) 2026 Rodimus

The analog half of the M-37B audio board (Red Alert manual, GDI sheet 21 = PDF page 58, 17B-20572 sheet 2 of 2), as
one engine program. Triggers = the AY's port B (Y0-Y6, open-collector buffered, 1k pull-ups: active high, as the
games drive them: gameplay idles 0C, Y0 pulses ~0.9 s, Y4 / Y5 short pulses). NOISE = AY channel C (the games keep a
noise tone on it) buffered by TR1: here the 1-bit "channel C volume index is not 0".

Sources (rtl/boards/m27/m27_board.sv): 0 = AY port B, 1 bit 0 = channel C noise. Rate: 50 MHz / TICK 1024.
Supply: the 555s and LM3900s are taken at +12 V (#unverified: the sheet does not show which rail feeds them).

Left out (recorded in the vault note iremm10_schematic_facts.md):
  Y6 / TR9 / R42 / C39: as read it passes the channel C noise into the Y3 filter whenever Y6 is low, i.e. a permanent
     rumble (Y6 is never set); not modelled until a recording or a better scan settles it.
  Y2 / TR4 / IC27 slow oscillator (C35 22 uF, C36 2.2 uF) sweeping IC23's CV: Y2 is held high in play, which stops it;
     IC23 runs at its nominal rate.
"""
import math
import sys

sys.path.insert(0, "/Work/Projects/RodimusCoresMaster_MiSTer/tools")
import dsnd                                       # noqa: E402  (the master assembler)

TICK = 1024
CLOCK = 50.0e6
ONE = dsnd.ONE
q = dsnd.q
K, U = 1e3, 1e-6
VP = 12.0
VH = VP - 0.6                                     # a node charged through a diode / transistor from the rail

# Y4 / Y5 explosions: Y high -> R56 / R48 1k + D3 / D2 charge C62 / C47 47 uF (47 ms); Y low -> it discharges through
# R57 / R50 2.2k whenever the noise turns TR7 / TR6 on (103 ms), and TR7 / TR6 chop the node: signal = env while the
# noise is low. C63 / C49 0.1 uF into R59 / R52 100k, LM3900 multiple-feedback low pass, gain R60 / R59 = 2.2:
EXP4 = dict(fc=1 / (2 * math.pi * math.sqrt(220 * K * 220 * K * 0.0022 * U * 470e-12)), q=0.515)    # 711 Hz
EXP5 = dict(fc=1 / (2 * math.pi * math.sqrt(220 * K * 220 * K * 0.0022 * U * 680e-12)), q=0.428)    # 591 Hz (C64
#   equivalent on Y5 unreadable: 0.0022 uF as Y4 #unverified), then R74 220 / C67 1 uF
# Y3: IC21 555 (R10 150k, C21 0.1 uF, discharge on 6 / 7 / 2: 10.4 ms) triggering IC22 one-shot (R12 220k, C24
# 0.01 uF, CV held at Vcc / 2 by R13 10k: 1.52 ms); both reset by Y3. R77 10k / R76 1.5k divider (1.57 V) -> C38 ->
# R41 100k -> IC27 multiple-feedback low pass (R40 220k, C44 0.01 uF, C42 0.001 uF: ~229 Hz #unverified Q)
Y3_PER, Y3_PW = 0.693 * 150 * K * 0.1 * U, 0.693 * 220 * K * 0.01 * U
Y3_LEVEL = VP * 1.5 / 11.5
Y3_LP = 1 / (2 * math.pi * math.sqrt(220 * K * 220 * K * 0.01 * U * 0.001 * U))
# Y1: IC23 555 astable (R75 47k, R17 27k, C30 0.033 uF: 432 Hz, high 73 %), reset by Y1 -> IC12 -> TR8 (R66 10k): a
# 0 / 12 V square into the same filter through R39 220k
Y1_TH, Y1_TL = 0.693 * (47 + 27) * K * 0.033 * U, 0.693 * 27 * K * 0.033 * U
# Y0: IC26 555 sawtooth: TR2 current source (R25 33k, base = R24 / R23 56k divider over C33 10 uF), C40 4700 pF between
# the CV-set thresholds 3 / 6 V (R26 10k on CV); C33 held low through D4 while Y0 is low, charges through 112k
# (1.12 s) while high, so the pitch falls ~10.8 -> 4 kHz over a 0.9 s pulse. Each discharge pulses the 555 output low
# (~1 us) which turns TR3 off and lets the TR10 envelope (Y0 via C75) through R82 10k: one-sample pulses scaled by
# 1 us x FS (energy equivalent)
Y0_PULSE = 1e-6
# mixer: IC29 LM3900, R62 100k feedback; inputs (pots at full) R69 680k (Y0), R72 68k (Y3 / Y1 filter), R70 100k (Y4),
# R71 47k (Y5); MEOUT (AY A + B) stays in the board's digital mix
MIX = dict(y0=100 / 680, y3=100 / 68, y4=100 / 100, y5=100 / 47)
OUT_SCALE = 0.0175                                # Y5 explosion peak ~12k of 32768


class M37B(dsnd.Board):
    def level(self, reg):
        self.op("LDI", imm=0)
        self.op("LDIF", imm=ONE)
        self.op("ST", reg)

    def clip(self, reg, lo, hi):
        self.op("MAXI", imm=q(lo))
        self.op("MINI", imm=q(hi))
        self.op("ST", reg)

    def explosion(self, p, bit, lp, rc=None):
        """Y<bit> explosion: env (charge while high, discharge while low and noise high), chopped by the noise,
        AC-coupled, low pass, gain 2.2, LM3900 swing +-5.5 V"""
        self.op("BIT", 0, self.src(dsnd.LATCH1, bit))
        at = self.skip_if(False)
        self.op("LDI", imm=q(VH))                     # Y high: charge (1k, 47 uF)
        self.op("RC", p + "_e", imm=dsnd.k_rc(1 * K * 47 * U))
        at2 = self.jump()
        self.land(at)
        self.op("BIT", 0, self.src(dsnd.LATCH2, 0))   # Y low: discharge while TR on (2.2k, 47 uF)
        at3 = self.skip_if(False)
        self.op("LDI", imm=0)
        self.op("RC", p + "_e", imm=dsnd.k_rc(2.2 * K * 47 * U))
        self.land(at3)
        self.land(at2)
        self.op("BIT", 0, self.src(dsnd.LATCH2, 0))   # chopped: 0 while the noise is high
        self.op("LD", p + "_e")
        self.op("LDIF", imm=0)
        self.op("ST", p + "_c")
        self.crfilter(p + "_h", p + "_c", 100 * K, 0.1 * U)
        self.filter2(p + "_l", p + "_h", lp["fc"], 1 / lp["q"], "lp")
        self.op("LD", p + "_l")
        self.op("MULI", imm=q(-2.2))
        self.clip(p + "_o", -5.5, 5.5)
        if rc:
            self.rcfilter(p + "_r", p + "_o", *rc)

    def phase_gate(self, p, bit, th, tl):
        """free-running high th / low tl, held reset (low, cap at the low threshold: first high = th) while Y<bit> is
        low; p_s = 1.0 while high"""
        per = th + tl
        self.op("BIT", 0, self.src(dsnd.LATCH1, bit))
        at = self.skip_if(True)
        self.op("LDI", imm=0)
        self.op("ST", p + "_p")
        self.op("ST", p + "_s")
        at2 = self.jump()
        self.land(at)
        self.op("LD", p + "_p")
        self.op("ADDI", imm=q(1 / dsnd.FS))
        self.op("CMPI", imm=q(per))
        self.op("ADDI", imm=-q(per))
        self.op("STF", p + "_p")
        self.op("ADDI", imm=q(per))
        self.op("STNF", p + "_p")
        self.op("LD", p + "_p")
        self.op("CMPI", imm=q(th))
        self.op("NOT")
        self.level(p + "_s")
        self.land(at2)

    def drone(self):
        """Y3 pulse train + Y1 square -> AC coupling -> IC27 low pass"""
        # IC21 period with IC22's pulse at its start: high Y3_PW, low the rest
        self.phase_gate("y3", 3, Y3_PW, Y3_PER - Y3_PW)
        self.phase_gate("y1", 1, Y1_TH, Y1_TL)
        self.op("LD", "y3_s")
        self.op("MULI", imm=q(Y3_LEVEL))
        self.op("MACI", "y1_s", imm=q(VP * 100 / 220))    # 12 V through R39 220k vs R41 100k
        self.op("ST", "dr_i")
        self.crfilter("dr_h", "dr_i", 100 * K, 0.1 * U)
        self.filter2("dr_l", "dr_h", Y3_LP, 2.0, "lp")
        self.op("LD", "dr_l")
        self.op("MULI", imm=q(-2.2))
        self.clip("dr_o", -5.5, 5.5)

    def whistle(self):
        """Y0: C33 sweep, TR2 current, C40 sawtooth 3 -> 6 V; one-sample output pulse per discharge"""
        dt = 1.0 / dsnd.FS
        self.op("BIT", 0, self.src(dsnd.LATCH1, 0))
        at = self.skip_if(True)
        self.op("LDI", imm=q(0.8))                    # Y0 low: C33 held at the 7407 low + D4, 555 reset (cap at 3 V)
        self.op("ST", "w_c33")
        self.op("LDI", imm=q(3.0))
        self.op("ST", "w_v")
        self.op("LDI", imm=0)
        self.op("ST", "w_o")
        at2 = self.jump()
        self.land(at)
        self.op("LDI", imm=q(VP))                     # C33 charges toward 12 V through R24 + R23 (112k)
        self.op("RC", "w_c33", imm=dsnd.k_rc(112 * K * 10 * U))
        # I (uA) = (12 - (12 + c33) / 2 - 0.6) / 33k = (5.4 - c33 / 2) / 0.033 ; dV = I dt / 4700 pF
        k = dt / 4700e-12 * 1e-6
        self.op("MULI", imm=q(-0.5 / 0.033 * k))
        self.op("ADDI", imm=q(5.4 / 0.033 * k))
        self.op("MAXI", imm=0)
        self.op("ADD", "w_v")
        self.op("CMPI", imm=q(6.0))                   # threshold: discharge to 3 V, output pulse
        self.op("ADDI", imm=q(-3.0))
        self.op("STF", "w_v")
        self.op("ADDI", imm=q(3.0))
        self.op("STNF", "w_v")
        self.op("LDI", imm=0)
        self.op("LDIF", imm=q(VH * Y0_PULSE * dsnd.FS))
        self.op("ST", "w_o")
        self.land(at2)


def build(variant=5, fs=None):
    """program bytes for the M-37B boards (variants 5 Red Alert, 6 WW III, 7 Panther)"""
    dsnd.set_fs(fs if fs else CLOCK / TICK)
    b = M37B(f"iremm10_m37b_v{variant}")
    b.explosion("x4", 4, EXP4)
    b.explosion("x5", 5, EXP5, rc=(220.0, 1 * U))
    b.drone()
    b.whistle()
    b.op("LDI", imm=0)
    for reg, w in (("w_o", MIX["y0"]), ("dr_o", MIX["y3"]), ("x4_o", MIX["y4"]), ("x5_r", MIX["y5"])):
        b.op("MACI", reg, imm=q(w))
    b.op("ST", "mix")
    b.crfilter("mix_ac", "mix", 50 * K, 1 * U)        # C61 1 uF into VR1 50k
    b.output("mix_ac", OUT_SCALE)
    b.finish()
    return b.binary()


if __name__ == "__main__":
    from pathlib import Path
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(".")
    p = build()
    (out / "dsnd_m37b.bin").write_bytes(p)
    print(f"M-37B: {len(p)} bytes at {CLOCK / TICK:.1f} Hz")
