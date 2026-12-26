// md5_bench -- not a ctest: prints the cost of the optimised md5 against the original (md5_reference.cc).
// Same bytes in, same bytes out (md5_base64_test proves that); this only times them.
#include <array>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <string>
#include <string_view>
#include "arc/hash.hh"
namespace arc_ref { std::array<std::uint8_t, 16> md5(std::string_view input); }

template <class F> static double best_mb_s(F f, const std::string& s, int reps) {
    double best = 1e30;
    for (int r = 0; r < 7; ++r) {
        auto t0 = std::chrono::steady_clock::now();
        std::uint8_t sink = 0;
        for (int i = 0; i < reps; ++i) sink ^= f(s)[0];
        auto t1 = std::chrono::steady_clock::now();
        asm volatile("" ::"r"(sink));
        best = std::min(best, std::chrono::duration<double>(t1 - t0).count());
    }
    return (double)s.size() * reps / best / 1e6;
}
int main() {
    for (std::size_t size : {64u, 1024u, 65536u, 4u << 20}) {
        std::string s(size, 'x');
        for (std::size_t i = 0; i < size; ++i) s[i] = (char)(i * 131 + 7);
        const int reps = (int)std::max<std::size_t>(1, (64u << 20) / size);
        const double a = best_mb_s([](const std::string& x) { return arc_ref::md5(x); }, s, reps);
        const double b = best_mb_s([](const std::string& x) { return arc::md5(x); }, s, reps);
        std::printf("%8zu bytes: original %8.1f MB/s   optimised %8.1f MB/s   x%.3f\n", size, a, b, b / a);
    }
}
