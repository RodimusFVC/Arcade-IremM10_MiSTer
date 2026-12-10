"""IremM10 sound board programs for the dsnd_engine (rtl/rodimus/dsnd_engine, MRA index 5).
Copyright (C) 2026 Rodimus

The M-10 sound board (IPM Invader manual, PDF page 33, sheet UD-200128; traced in the vault note
iremm10_schematic_facts.md) as one engine program. M11 / M15 sets: original sound source unavailable (no schematic,
no recordings); the M-10 circuits stand in, triggered from those boards' A100 latch the way MAME picks its samples.

Sources (board RTL): 0 = A400 control latch, 1 = A100 sound latch (M11 / M15), 2 bit 0 = flips on every A400 write
(M10: each write fires the selected sound, as the decoder is strobed by the write). build(variant, fs) assembles the program
for one board variant at that set's sample rate (core clock / TICK 1024: 50 MHz for M10, 46.92 MHz for M11 / M15).

Units: volts at each circuit's output; the bus mix weights each sound by 1 / its series resistor into the "A" bus.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, "/Work/Projects/RodimusCoresMaster_MiSTer/tools")
import dsnd                                       # noqa: E402  (the master assembler, as gen_mra.py imports mra_lib)

TICK = 1024                                       # = rtl/iremm10_dispatcher.sv dsnd_0 (engine maximum 1024)
CLOCK = {1: 50.0e6, 2: 46.92e6, 3: 46.92e6, 4: 46.92e6}     # pll_switch set of each variant
ONE = dsnd.ONE
q = dsnd.q
LN2, LN3 = math.log(2.0), math.log(3.0)

# --- circuit values (sheet UD-200128) -------------------------------------------------------------------------
REPLAY_MONO = 1.1 * 33e3 * 22e-6                  # IC3 NE555 monostable, R11 33k, C26 22 uF: 0.80 s
REPLAY_RA, REPLAY_RB, REPLAY_C = 100e3, 47e3, 0.047e-6     # IC4 NE555 astable: R84, R83, C28 -> 158 Hz
ADV_MONO = 1.1 * 47e3 * 1e-6                      # IC5 NE555 monostable, R89 47k, C31 1 uF: 52 ms
# IC6 7400 two-gate multivibrator (D8 + R87 12k, D4 + R90 1.2k, C33 / C34 4.7 uF): a TTL gate oscillator has no
# closed-form period; 64 Hz / 50 % is fitted to the IPM recording 4.wav (#unverified until the gate is simulated)
ADV_F, ADV_DUTY = 64.0, 0.5
LOGIC_HI = 3.5                                    # 7408 / 7400 output high (V)
UFO = dict(slf_res=120e3, slf_cap=1e-6, vco_res=3.9e3, vco_cap=0.22e-6, amp_res=150e3, fb_res=10e3)
K, M_, U = 1e3, 1e6, 1e-6
VP = 12.0                                         # LM3900 / CD4006 supply
# noise: IC15 XOR CMOS astable (R4 56k, C2 1000 pF; R3 560k = the usual 10 x series resistor): 1 / (2.2 R C) = 8.1 kHz
# clocking the IC12 CD4006 LFSR (taps #unverified: the engine's 31-bit LFSR stands in), 0 / 12 V
NOISE_F = 1.0 / (2.2 * 56 * K * 1000e-12)
# beam explosion: IC1 74123 (R176 27k, C83 10 uF) = 0.28 R C x (1 + 0.7 / R) us form for C > 1 nF: 0.28 x 27k x 10 uF
# IC11 13/8/9 = Norton one-shot (DISC_OP_AMP_1SHT_1: r1 R9 4.7M, r2 R10 100k, c2 C8 470 pF, r3 R12 1M, r4 R13 1M, c1 C5
# 2.2 uF, r5 R11 2.2M), length BEAM_LEN. IC11 12/11/10 = Norton TVCA (DISCRETE_OP_AMP_TRIG_VCA): v1 = the one-shot
# output, r5 R14 10k + D3 into c1 C6 1 uF, r7 R17 680k; r1 R15 2.7M to vP, r2 R16 680k from the noise, r4 R18 680k
BEAM_TVCA = dict(r1=2.7 * M_, r2=680 * K, r4=680 * K, r5=10 * K, r7=680 * K, c1=1 * U, v1=VP - dsnd.VBE, vP=VP,
                 f2=dsnd.FN_TRG0)

# series resistor of each sound into the A bus (after its volume pot; pots taken at the same setting)
# tank shooting (sheet values; R33 read 3.3M: with 1.3M the VCO and the output modulation never overlap, with 3.3M the
# sound lasts while the ramp falls 9.8 -> 3 V = 0.29 s, recording 1.wav 0.28 s). 74123 pulse C85 assumed 10 uF as C83 / C86.
#   IC10 2/3/4 Norton one-shot (R26 4.7M, R25 100k, C11 470 pF, R27 1M, R29 1M, C12 0.22 uF, R28 2.2M): TANK_LEN
#   IC10 12/11/10 Norton integrator: + R30 10k from the gate, - R35 1.5M from vP, C13 0.33 uF: ramp up 3.3 V / ms, down 23 V / s
#   IC11 3/2/4 + IC14 1/6/5 Norton VCO (MAME OSCILLATOR_VCO_3 layout): C14 330 pF; - input: R33 3.3M from vP (ramp and
#     noise paths on the scan left out: see tank()); Schmitt R38
#     560k (r3), R39 1M (r5), R40 2.2M (r4); square back to the integrator + through R41 1M (r2)
#   IC10 13/8/9: + R37 470k from D6, - R42 560k from the square + R50 2.7M from vP, R49 560k feedback
#   IC10 1/6/5 output: + R47 560k from C10 4.7 uF (kept full through D5 by the TR2 collector, R24 1k), - R45 2.7M from vP +
#     R44 560k from IC10 9, R46 560k feedback -> C21 0.1 uF -> R51 150k -> C22 1 uF -> VR2 -> R52 100k -> bus
PULSE_74123 = 0.28 * 27 * K * 10 * U * (1 + 0.7 / 27)    # IC1 / IC2 74123: 27k, 10 uF (C85 / C89 assumed as C83 / C86)


def norton_1sht_len(r1, r3, r4, r5, c1):
    """DISC_OP_AMP_1SHT_1 | NORTON length: c1 charges from the diode level toward the r3 / r4 divider of the high output
    until its current through r3 plus the r1 bias beats the r5 feedback"""
    vb, vh = dsnd.VBE, VP - dsnd.VBE
    thr = vb + r3 * (vh / r5 - vh / r1)
    tgt = (vh - vb) * r3 / (r3 + r4) + vb
    return dsnd.par(r3, r4) * c1 * math.log((tgt - 0.6) / (tgt - thr))


# Norton one-shots: each runs its own length once fired. Beam / blasting are driven from 74123 Q-bar (pin 12: fired at the
# pulse start), tank / invader from Q (pin 13: fired at the pulse end). The trigger edge ending the pulse does not cancel
# them: blasting 1.61 s + decay vs recording 8.wav 2.15 s (a cancelled one-shot would last 78 ms)
BEAM_LEN = norton_1sht_len(4.7 * M_, 1 * M_, 1 * M_, 2.2 * M_, 2.2 * U)         # 0.75 s
TANK_LEN = norton_1sht_len(4.7 * M_, 1 * M_, 1 * M_, 2.2 * M_, 0.22 * U)        # 75 ms
INV_LEN = norton_1sht_len(4.7 * M_, 1 * M_, 1 * M_, 2.2 * M_, 0.1 * U)          # 34 ms (IC7: R56, R57, R59, R58, C16)
BLAST_LEN = norton_1sht_len(4.7 * M_, 1 * M_, 1 * M_, 2.2 * M_, 4.7 * U)        # 1.61 s (IC14: R99, R100, R101, R98, C38)
# invader explosion: IC17 Norton integrator envelope (R60 10k from the one-shot, R61 1M from vP, C19 0.47 uF: 4.7 uF would
# ring for 3 s, recording 3.wav 0.30 s); IC16 2/3/4 + 1/6/5 slow saw (R69 1M, R90 120k, R71 10k, R73 1M, C24 0.22 uF, R92
# 100k: 5.6 Hz); IC16 13/8/9 + 12/11/10 + TR4 VCO (R94 470k, R95 1M, C25 330 pF, R79 680k, R77 1M, R78 1M); IC19 1/6/5
# output: + R62 680k (envelope), - R63 2.7M (vP) + R80 470k (VCO), R64 680k -> R66 47k / C18 / VR5 / R67 47k -> bus
# UFO blasting: IC14 12/11/10 one-shot; R102 10k + D11 -> 1 uF, decays through R103 680k; IC13 slow triangle (R115 1M, R114
# 120k, R113 470k, R112 1M, C41 0.1 uF, R116 100k: 6.4 Hz, recording pulses at 6.7 Hz); IC14 VCO + TR6 (R110 470k, R111 1M,
# C40 read "44UF": 470 pF #unverified, R107 680k, R108 1M, R129 1M); IC14 13/8/9 output: + R103, - R104 2.7M + R105 680k
# (VCO), R106 680k -> R119 47k / C42 / VR6 / R118 22k -> bus
R_BUS = dict(replay=22e3, adv=33e3, ufo=100e3, beam=22e3, tank=100e3, inv=47e3, blast=22e3)
OUT_SCALE = 0.15                                  # bus mix -> full scale (1.0 = 32768): loudest single sound (UFO blasting)
                                                  # peaks ~12k, the fleet march ~900 RMS, near Red Alert's levels


class M10(dsnd.Board):
    # ------------------------------------------------------------------ logic helpers
    def level(self, reg):
        """reg = F as 0 / 1.0"""
        self.op("LDI", imm=0)
        self.op("LDIF", imm=ONE)
        self.op("ST", reg)

    def rising(self, cur, prev):
        """F = cur went 0 -> 1 since the last sample; prev follows cur"""
        self.op("LD", cur)
        self.op("SUB", prev)
        self.op("ST", "_edge")
        self.op("LD", cur)
        self.op("ST", prev)
        self.op("LD", "_edge")
        self.op("CMPI", imm=q(0.5))

    def bit_level(self, reg, src, bit, invert=False):
        """reg = source bit (0 / 1.0), inverted if asked"""
        self.op("BIT", 1 if invert else 0, self.src(src, bit))
        self.level(reg)

    def m10_write(self):
        """_wr = 1.0 in the sample after any A400 write (source 2 bit 0 flips per write)"""
        self.bit_level("_tg", dsnd.LATCH3, 0)
        self.op("LD", "_tg")
        self.op("SUB", "_tg_q")
        self.op("ABS")
        self.op("CMPI", imm=q(0.5))
        self.level("_wr")
        self.op("LD", "_tg")
        self.op("ST", "_tg_q")

    def m10_fire(self, reg, n):
        """reg = 1.0 for the sample of an A400 write selecting sound n (bits 2:0), else 0: the decoder strobe"""
        self.m10_select(reg + "_s", n)
        self.op("LD", reg + "_s")
        self.op("MUL", "_wr")
        self.op("ST", reg)

    def m10_select(self, reg, n):
        """reg = 1.0 while A400 bits 2:0 == n (the sound-select decoder output for sound n)"""
        self.op("LDLM", 0, self.src(dsnd.LATCH1, 0), imm=0x07 | (16 << 8))
        self.op("ADDI", imm=-(n << 16))
        self.op("ABS")
        self.op("CMPI", imm=1)
        self.op("NOT")
        self.level(reg)

    def one_shot(self, out, trig_cur, trig_prev, t):
        """monostable: a rising trigger loads t seconds; out = 1.0 while time is left"""
        tm = out + "_t"
        self.rising(trig_cur, trig_prev)
        self.op("LDI", imm=q(t))
        self.op("STF", tm)
        self.op("LD", tm)
        self.op("ADDI", imm=-q(1.0 / dsnd.FS))
        self.op("MAXI", imm=0)
        self.op("ST", tm)
        self.op("CMPI", imm=1)
        self.level(out)

    def gated_square(self, out, en, th, tl, t1, level):
        """oscillator held reset while en = 0 (cap at 0 V: first high lasts t1), then high th / low tl; out = level
        while high and enabled, else 0. Times in seconds."""
        ph = out + "_p"
        self.op("LD", en)
        self.op("CMPI", imm=q(0.5))
        at = self.skip_if(True)
        self.op("LDI", imm=q(th - t1))                # reset: start so that the first high lasts t1
        self.op("ST", ph)
        self.op("LDI", imm=0)
        self.op("ST", out)
        at2 = self.jump()
        self.land(at)
        self.op("LD", ph)
        self.op("ADDI", imm=q(1.0 / dsnd.FS))
        self.op("CMPI", imm=q(th + tl))
        self.op("ADDI", imm=-q(th + tl))
        self.op("STF", ph)
        self.op("ADDI", imm=q(th + tl))
        self.op("STNF", ph)
        self.op("LD", ph)
        self.op("CMPI", imm=q(th))
        self.op("LDI", imm=q(level))
        self.op("LDIF", imm=0)
        self.op("ST", out)
        self.land(at2)

    # ------------------------------------------------------------------ circuits
    def replay(self, trig):
        self.one_shot("rp_en", trig, trig + "_q", REPLAY_MONO)
        self.replay_g("rp_en")

    def replay_g(self, gate):
        """IC3 one-shot (gate) gating IC4 astable (reset pin and IC7 AND) -> R85 / C50 -> VR4 -> R86 22k -> bus"""
        c = REPLAY_C
        th, tl, t1 = (REPLAY_RA + REPLAY_RB) * c * LN2, REPLAY_RB * c * LN2, (REPLAY_RA + REPLAY_RB) * c * LN3
        self.gated_square("rp_sq", gate, th, tl, t1, LOGIC_HI)

    def advancing(self, trig):
        self.one_shot("av_en", trig, trig + "_q", ADV_MONO)
        self.advancing_g("av_en")

    def advancing_g(self, gate):
        """IC5 one-shot (gate) enabling the IC6 multivibrator -> IC7 -> R91 / C51 / R92 / C52 ladder -> R93 -> bus"""
        per = 1.0 / ADV_F
        self.gated_square("av_sq", gate, per * ADV_DUTY, per * (1 - ADV_DUTY), per * ADV_DUTY, LOGIC_HI)
        self.rcfilter("av_f1", "av_sq", 100.0, 10e-6)
        self.rcfilter("av_f2", "av_f1", 100.0, 4.7e-6)

    def ufo(self, inhibit):
        """IC9 SN76477 (SLF sweeps the VCO, mixer = VCO, envelope one-shot with no parts) -> R126 / C47 / VR7 / R127"""
        self.sn76477_slf_vco("uf", inhibit, scale=1.0, **UFO)

    def noise(self):
        """IC12 CD4006 LFSR at the IC15 clock, 0 / 12 V (shared by the four noise sounds)"""
        self.lfsr_noise("nz", NOISE_F, VP, VP / 2)

    def beam(self, trig):
        """trig = the IC11 one-shot gate (0 / 1.0). IC11 TVCA on the noise -> R20 560 / C7 0.1 uF ->
        R21 6.8k / C8 0.1 uF -> R22 2.2k / C9 1 uF -> VR1 -> R23 22k -> bus"""
        self.tvca("bx_v", BEAM_TVCA, trig=(trig, 0, 0), inp=("nz", 0.0))
        self.rcfilter("bx_f1", "bx_v", 560.0, 0.1 * U)
        self.rcfilter("bx_f2", "bx_f1", 6.8 * K, 0.1 * U)

    def clamp_st(self, reg, lo, hi):
        self.op("MAXI", imm=q(lo))
        self.op("MINI", imm=q(hi))
        self.op("ST", reg)

    def tank(self, trig):
        """tank shooting, trig = the IC10 one-shot gate; stages as listed at PULSE_74123 (units: V, uA, M ohm, uF)"""
        vb, vh = dsnd.VBE, VP - dsnd.VBE
        dt = 1.0 / dsnd.FS
        # IC10 12/11/10 ramp
        up, dn = ((vh - vb) / 0.010 - vh / 1.5) / 0.33 * dt, -(vh / 1.5) / 0.33 * dt      # V per sample
        self.op("LD", trig)
        self.op("CMPI", imm=q(0.5))
        self.op("LDI", imm=q(dn))
        self.op("LDIF", imm=q(up))
        self.op("ADD", "tk_r")
        self.clamp_st("tk_r", 0.0, vh)
        # D6 cathode, node X, VCO input current (uA): ramp via D6 + 4.7M, X via 1.3M, vP via 3.3M
        self.op("LD", "tk_r")
        self.op("ADDI", imm=q(-0.6))
        self.op("MAXI", imm=q(vb))
        self.op("ST", "tk_d6")
        # VCO input current: R33 3.3M from vP only. The scan also suggests the ramp (D6 + R36, R31 + R34) and the noise
        # (C49 + R32) reach this input; every such reading sweeps or noise-modulates the pitch, while recording 1.wav is a
        # steady, narrow 2.6 kHz = this VCO's rest frequency (2.5 kHz). The ramp acts through IC10 13 (depth) only.
        i_n = (vh - vb) / 3.3                                                # uA
        # integrator (C14): rises at (i+ - i-) while the square is high (i+ = (vh - vb) / R41 1M), falls at i- while low
        k = dt / 330e-6                                                     # V per uA per sample
        self.op("LD", "tk_sq")
        self.op("CMPI", imm=q(0.5))
        self.op("LDI", imm=q(-i_n * k))
        self.op("LDIF", imm=q(((vh - vb) / 1.0 - i_n) * k))
        self.op("ADD", "tk_v")
        self.clamp_st("tk_v", 0.0, vh)
        # Schmitt (IC14): square high -> low at v >= vb + (vh - vb + (vh - vb) / 2.2) x 0.56, low -> high at v <= vb + (vh - vb) x 0.56
        t_hi = vb + ((vh - vb) / 1.0 + (vh - vb) / 2.2) * 0.56
        t_lo = vb + ((vh - vb) / 1.0) * 0.56
        self.op("CMPI", imm=q(t_hi))
        self.op("LDI", imm=0)
        self.op("STF", "tk_sq")
        self.op("LD", "tk_v")
        self.op("CMPI", imm=q(t_lo) + 1)
        self.op("LDI", imm=ONE)
        self.op("STNF", "tk_sq")
        # IC10 9: 0.56 x ((d6 - vb) / 0.47 - (sq x vh - vb)+ / 0.56 - vh / 2.7), 0 .. vh
        self.op("LD", "tk_sq")
        self.op("MULI", imm=q(vh))
        self.op("ADDI", imm=q(-vb))
        self.op("MAXI", imm=0)
        self.op("MULI", imm=q(-1.0))
        self.op("ADDI", imm=q(-0.56 * vh / 2.7))
        self.op("ST", "tk_9")
        self.op("LD", "tk_d6")
        self.op("ADDI", imm=q(-vb))
        self.op("MULI", imm=q(0.56 / 0.47))
        self.op("ADD", "tk_9")
        self.clamp_st("tk_9", 0.0, vh)
        # IC10 5: p - 0.56 vh / 2.7 - v9, 0 .. vh; AC-coupled by C21 / R51 (+ VR2 50k)
        # C10 (D5 from the TR2 collector, high except during the 74123 pulse) stays full: p = 12 - 0.6 V
        self.op("LD", "tk_9")
        self.op("MULI", imm=-ONE)
        self.op("ADDI", imm=q(VP - 0.6 - 0.56 * vh / 2.7))
        self.clamp_st("tk_o", 0.0, vh)

    def m10_decode(self, table):
        """on an A400 write (source 2 bit 0 flipped), load the timer of the selected sound: table = [(n, timer, seconds)]"""
        self.op("BIT", 0, self.src(dsnd.LATCH3, 0))
        self.level("_tg")
        self.op("SUB", "_tg_q")
        self.op("ST", "_d")
        self.op("LD", "_tg")
        self.op("ST", "_tg_q")
        self.op("LD", "_d")
        self.op("ABS")
        self.op("CMPI", imm=q(0.5))
        at = self.skip_if(False)
        self.op("LDLM", 0, self.src(dsnd.LATCH1, 0), imm=0x07 | (16 << 8))
        self.op("ST", "_sel")
        for n, tm, t in table:
            self.op("LD", "_sel")
            self.op("ADDI", imm=-(n << 16))
            self.op("ABS")
            self.op("CMPI", imm=1)                    # F = not selected
            self.op("LDI", imm=q(t))
            self.op("STNF", tm)
        self.land(at)

    def edge_fire(self, src, bit, falling, tm, t):
        """load timer tm with t seconds on a rising (falling) edge of source bit"""
        cur = f"_e{src}_{bit}"
        self.bit_level(cur, src, bit, invert=falling)
        self.rising(cur, cur + "_q")
        self.op("LDI", imm=q(t))
        self.op("STF", tm)

    def timer_gate(self, g, tm, length=None):
        """count tm down; g = 1.0 while tm > 0 (length None) or while 0 < tm <= length (a one-shot fired when an earlier
        stage of length tm0 - length ends)"""
        dt = q(1.0 / dsnd.FS)
        self.op("LD", tm)
        self.op("ADDI", imm=-dt)
        self.op("MAXI", imm=0)
        self.op("ST", tm)
        if length is None:
            self.op("CMPI", imm=1)
        else:
            c, h = (q(length) + dt) // 2, (q(length) - dt) // 2       # inside: dt <= tm <= length
            self.op("ADDI", imm=-c)
            self.op("ABS")
            self.op("CMPI", imm=h + 1)
            self.op("NOT")
        self.level(g)

    def falling_shot(self, out, src, t):
        """one-shot of t seconds fired when register src falls 1 -> 0"""
        self.op("LDI", imm=ONE)
        self.op("SUB", src)
        self.op("ST", out + "_n")
        self.one_shot(out, out + "_n", out + "_nq", t)

    def norton_slow_osc(self, p, r_in, c, r_bias=1 * M_, r_fb=120 * K, r_th=100 * K, r_neg=1 * M_):
        """Norton Schmitt (r_bias vP -> +, r_fb out -> +, r_th integrator -> -) + Norton integrator (r_in Schmitt -> +,
        r_neg vP -> -, c): p_v = the integrator output"""
        vb, vh, dt = dsnd.VBE, VP - dsnd.VBE, 1.0 / dsnd.FS
        up = ((vh - vb) / r_in - (VP - vb) / r_neg) / c * dt
        dn = -(VP - vb) / r_neg / c * dt
        self.op("LD", p + "_s")
        self.op("CMPI", imm=q(0.5))
        self.op("LDI", imm=q(dn))
        self.op("LDIF", imm=q(up))
        self.op("ADD", p + "_v")
        self.clamp_st(p + "_v", 0.0, vh)
        self.op("CMPI", imm=q(vb + r_th * ((VP - vb) / r_bias + (vh - vb) / r_fb)))
        self.op("LDI", imm=0)
        self.op("STF", p + "_s")
        self.op("LD", p + "_v")
        self.op("CMPI", imm=q(vb + r_th * (VP - vb) / r_bias) + 1)
        self.op("LDI", imm=ONE)
        self.op("STNF", p + "_s")

    def norton_tri_vco(self, p, vm, r_a, r_b, c, r_in=680 * K, r_fb=1 * M_, r_neg=1 * M_):
        """Norton integrator (r_a vm -> +, shorted by the transistor while the Schmitt is high; r_b vm -> -; c) + Schmitt
        (r_in integrator -> +, r_fb out -> +, r_neg vP -> -): p_v = the triangle, rate x (vm - VBE)"""
        vb, vh, dt = dsnd.VBE, VP - dsnd.VBE, 1.0 / dsnd.FS
        self.op("LD", vm)
        self.op("ADDI", imm=q(-vb))
        self.op("MAXI", imm=0)
        self.op("ST", p + "_m")
        self.op("LD", p + "_s")
        self.op("CMPI", imm=q(0.5))
        self.op("LDI", imm=q((1 / r_a - 1 / r_b) / c * dt))
        self.op("LDIF", imm=q(-(1 / r_b) / c * dt))
        self.op("MUL", p + "_m")
        self.op("ADD", p + "_v")
        self.clamp_st(p + "_v", 0.0, vh)
        self.op("CMPI", imm=q(vb + r_in * (VP - vb) / r_neg))
        self.op("LDI", imm=ONE)
        self.op("STF", p + "_s")
        self.op("LD", p + "_v")
        self.op("CMPI", imm=q(vb + r_in * ((VP - vb) / r_neg - (vh - vb) / r_fb)))
        self.op("LDI", imm=0)
        self.op("STNF", p + "_s")

    def norton_sub(self, out, env, r_env, tri, r_tri, rf, r_bias=2.7 * M_):
        """Norton amplifier: rf x ((env - VBE) / r_env - (vP - VBE) / r_bias - (tri - VBE) / r_tri), 0 .. vP - VBE"""
        vb, vh = dsnd.VBE, VP - dsnd.VBE
        self.op("LD", tri)
        self.op("ADDI", imm=q(-vb))
        self.op("MAXI", imm=0)
        self.op("MULI", imm=q(-rf / r_tri))
        self.op("ADDI", imm=q(-rf * (VP - vb) / r_bias))
        self.op("ST", out)
        self.op("LD", env)
        self.op("ADDI", imm=q(-vb))
        self.op("MAXI", imm=0)
        self.op("MULI", imm=q(rf / r_env))
        self.op("ADD", out)
        self.clamp_st(out, 0.0, vh)

    def invader(self, trig):
        """invader explosion, trig = the IC7 one-shot gate (stages at INV_LEN)"""
        vb, vh, dt = dsnd.VBE, VP - dsnd.VBE, 1.0 / dsnd.FS
        self.op("LD", trig)                                           # IC17 envelope ramp
        self.op("CMPI", imm=q(0.5))
        self.op("LDI", imm=q(-(VP - vb) / (1 * M_) / (0.47 * U) * dt))
        self.op("LDIF", imm=q(((vh - vb) / (10 * K) - (VP - vb) / (1 * M_)) / (0.47 * U) * dt))
        self.op("ADD", "iv_e")
        self.clamp_st("iv_e", 0.0, vh)
        self.norton_slow_osc("iv_s", 10 * K, 0.22 * U)
        self.norton_tri_vco("iv_t", "iv_s_v", 470 * K, 1 * M_, 330e-12)
        self.norton_sub("iv_o", "iv_e", 680 * K, "iv_t_v", 470 * K, 680 * K)

    def blast(self, trig):
        """UFO blasting, trig = the IC14 one-shot gate (stages at INV_LEN)"""
        vh = VP - dsnd.VBE
        self.op("LD", trig)                                           # R102 10k + D11 -> 1 uF, decays through R103
        self.op("CMPI", imm=q(0.5))
        at = self.skip_if(False)
        self.op("LDI", imm=q(vh - 0.6))
        self.op("RC", "bl_e", imm=dsnd.k_rc(10 * K * 1 * U))
        at2 = self.jump()
        self.land(at)
        self.op("LDI", imm=q(dsnd.VBE))
        self.op("RC", "bl_e", imm=dsnd.k_rc(680 * K * 1 * U))
        self.land(at2)
        self.norton_slow_osc("bl_s", 470 * K, 0.1 * U)
        self.norton_tri_vco("bl_t", "bl_s_v", 470 * K, 1 * M_, 470e-12)
        self.norton_sub("bl_o", "bl_e", 680 * K, "bl_t_v", 680 * K, 680 * K)

    def bus(self, parts):
        """A bus: sum of sound / series R, AC-coupled (1 uF into the bus: ~22 ms), scaled to full scale"""
        self.op("LDI", imm=0)
        for reg, r in parts:
            self.op("MACI", reg, imm=q(10e3 / r))      # currents in units of 1 V / 10k
        self.op("ST", "bus")
        self.crfilter("bus_ac", "bus", 22e3, 1e-6)
        self.output("bus_ac", OUT_SCALE)


def build(variant, fs=None):
    """program bytes for a board variant (1 M10, 2 / 3 M11, 4 M15)"""
    dsnd.set_fs(fs if fs else CLOCK[variant] / TICK)
    b = M10(f"iremm10_v{variant}")
    if variant == 1:                                   # M10: A400 bits 2:0 = sound (strobed by the write), bit 3 low = UFO
        b.m10_decode([(1, "tm_tk", PULSE_74123 + TANK_LEN), (2, "tm_bx", BEAM_LEN), (3, "tm_iv", PULSE_74123 + INV_LEN),
                      (4, "tm_rp", REPLAY_MONO), (5, "tm_av", ADV_MONO), (6, "tm_bl", BLAST_LEN)])
        b.noise()
        b.timer_gate("bx_g", "tm_bx")                  # 2 base explosion -> beam explosion
        b.beam("bx_g")
        b.timer_gate("tk_g", "tm_tk", TANK_LEN)        # 1 missile -> tank shooting (fired at the 74123 pulse end)
        b.tank("tk_g")
        b.timer_gate("iv_g", "tm_iv", INV_LEN)         # 3 invader hit -> invader explosion (pulse end)
        b.invader("iv_g")
        b.timer_gate("bl_g", "tm_bl")                  # 6 saucer hit -> UFO blasting
        b.blast("bl_g")
        b.timer_gate("rp_en", "tm_rp")                 # 4 bonus base -> replay
        b.replay_g("rp_en")
        b.timer_gate("av_en", "tm_av")                 # 5 fleet move -> advancing invaders
        b.advancing_g("av_en")
        b.ufo((dsnd.LATCH1, 3))                        # inhibit = A400 bit 3 high
    elif variant in (2, 3):                            # M11 stand-in (MAME's sample picks): A100 rising bit 0 = missile,
        b.edge_fire(dsnd.LATCH2, 0, False, "tm_tk", PULSE_74123 + TANK_LEN)    # 1 = explosion, 2 = bonus;
        b.edge_fire(dsnd.LATCH2, 1, False, "tm_bx", BEAM_LEN)                  # bit 4 high = UFO loop
        b.edge_fire(dsnd.LATCH2, 2, False, "tm_rp", REPLAY_MONO)
        b.noise()
        b.timer_gate("bx_g", "tm_bx")
        b.beam("bx_g")
        b.timer_gate("tk_g", "tm_tk", TANK_LEN)
        b.tank("tk_g")
        b.timer_gate("rp_en", "tm_rp")
        b.replay_g("rp_en")
        b.ufo((dsnd.LATCH4, 0))                        # source 3 is always 0: never inhibited by the node ...
        b.op("BIT", 1, b.src(dsnd.LATCH2, 4))          # ... silent while A100 bit 4 is low
        b.op("LDI", imm=0)
        b.op("STF", "uf")
    else:                                              # M15 stand-in (MAME's sample picks): A100 falling bit 6 = dot,
        b.edge_fire(dsnd.LATCH2, 6, True, "tm_tk", PULSE_74123 + TANK_LEN)     # 3 = explosion, 4 / 5 = lane change
        b.edge_fire(dsnd.LATCH2, 3, True, "tm_bx", BEAM_LEN)
        b.edge_fire(dsnd.LATCH2, 4, True, "tm_av", ADV_MONO)
        b.edge_fire(dsnd.LATCH2, 5, True, "tm_av", ADV_MONO)
        b.noise()
        b.timer_gate("bx_g", "tm_bx")
        b.beam("bx_g")
        b.timer_gate("tk_g", "tm_tk", TANK_LEN)
        b.tank("tk_g")
        b.timer_gate("av_en", "tm_av")
        b.advancing_g("av_en")
    parts = [("rp_sq", R_BUS["replay"]), ("av_f2", R_BUS["adv"]), ("uf", R_BUS["ufo"])]
    parts += [("bx_f2", R_BUS["beam"]), ("tk_o", R_BUS["tank"])]
    if variant == 1:
        parts += [("iv_o", R_BUS["inv"]), ("bl_o", R_BUS["blast"])]
    b.bus(parts)
    b.finish()
    return b.binary()


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(".")
    for v in (1, 2, 3, 4):
        p = build(v)
        (out / f"dsnd_m10_v{v}.bin").write_bytes(p)
        print(f"variant {v}: {len(p)} bytes at {CLOCK[v] / TICK:.1f} Hz")
