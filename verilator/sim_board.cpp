// IremM10 full-board sim. The shared driver (load, run, PPM capture, input map) is common/mister_sim.h;
// this file is the board_tb port wiring.
#include "Vboard_tb.h"
#include "common/mister_sim.h"

struct Core : ms::Board<Vboard_tb, Core> {
    static constexpr int  ports = 6, W = 320, H = 270;
    static constexpr long clk_hz = 50000000;                  // rtl/pll: outclk_0 at clock set 0 (M11 / M15: 46920000)
    // as on MiSTer: index 0 (ROMs) is downloaded before index 1 sets the variant, so load with variant 0
    void pre_load(Vboard_tb *t, const ms::Bytes &cfg) { t->variant = 0; t->core_byte = cfg[2]; t->flags2 = cfg[3]; }
    void post_load(Vboard_tb *t, const ms::Bytes &cfg) { t->variant = cfg[0]; }
    // index 0 (ROMs), then index 5 (the sound board program) when build_rom.py wrote one for the set
    std::vector<std::pair<int, ms::Bytes>> downloads(const ms::Bytes &img)
    {
        std::vector<std::pair<int, ms::Bytes>> d{{0, img}};
        ms::Bytes p = rom(".idx5.bin");
        if (!p.empty()) d.push_back({5, p});
        return d;
    }
    void set_index(Vboard_tb *t, int index) { t->ioctl_index = index; }
    void in_ports(Vboard_tb *t, const int *p)
    {
        t->in0 = p[0]; t->in1 = p[1]; t->in2 = p[2]; t->in3 = p[3]; t->in4 = p[4]; t->in5 = p[5];
    }
};

int main(int argc, char **argv) { Core c; return ms::run<Vboard_tb>(argc, argv, "testcard", c); }
