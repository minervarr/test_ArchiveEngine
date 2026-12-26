// md5_base64_test -- links the Lean model (lean/ArchiveProofs.lean) to the real code of arc_util.
//  * md5: the 301 digests printed by the Lean model (md5_vectors.inc), RFC 1321 vectors, and bit-for-bit
//    equality with the pre-optimisation implementation (md5_reference.cc) on thousands of lengths.
//  * base64: every one of the 2^24 three-byte blocks (the domain of base64_block_roundtrip), all 1- and
//    2-byte tails (rem1/rem2 theorems), RFC 4648 vectors, and the documented decoder leniencies.
#undef NDEBUG
#include <array>
#include <cassert>
#include <cstdint>
#include <cstdio>
#include <string>
#include <string_view>
#include <optional>
#include <vector>

#include "arc/base64.hh"
#include "base64_reference.hh"
#include <random>
#include "arc/hash.hh"

namespace arc_ref {
std::array<std::uint8_t, 16> md5(std::string_view input);
std::string md5_hex(std::string_view input);
}  // namespace arc_ref

namespace {

// Same stream as lean/Vectors.lean `inputBytes`.
std::string inputBytes(std::uint32_t n) {
    std::uint32_t x = 0x9E3779B9u + n;
    std::string out;
    out.reserve(n);
    for (std::uint32_t i = 0; i < n; ++i) {
        x ^= x << 13; x ^= x >> 17; x ^= x << 5;
        out.push_back(static_cast<char>(x & 0xFF));
    }
    return out;
}

struct Vec { std::uint32_t n; const char* hex; };
const Vec kVectors[] = {
#include "md5_vectors.inc"
};

constexpr char kAlpha[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

}  // namespace

int main() {
    // ---- md5 vs the Lean model -------------------------------------------------------------------
    for (const Vec& v : kVectors) assert(arc::md5_hex(inputBytes(v.n)) == v.hex);
    // RFC 1321 appendix A.5
    assert(arc::md5_hex("") == "d41d8cd98f00b204e9800998ecf8427e");
    assert(arc::md5_hex("a") == "0cc175b9c0f1b6a831c399e269772661");
    assert(arc::md5_hex("abc") == "900150983cd24fb0d6963f7d28e17f72");
    assert(arc::md5_hex("message digest") == "f96b697d7cb7938d525a2f31aaf161d0");
    assert(arc::md5_hex("abcdefghijklmnopqrstuvwxyz") == "c3fcd3d76192e4007dfb496cca67e13b");
    assert(arc::md5_hex("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789") ==
           "d174ab98d277d9f5a5611c2c9f419d9f");
    assert(arc::md5_hex("1234567890123456789012345678901234567890123456789012345678901234567890"
                        "1234567890") == "57edf4a22be3c955ac49da2e2107b67a");

    // ---- optimised md5 == original md5, bit for bit ----------------------------------------------
    for (std::uint32_t n = 0; n <= 4200; ++n) {
        const std::string s = inputBytes(n);
        assert(arc::md5(s) == arc_ref::md5(s));
    }
    std::uint32_t rng = 0xC0FFEE11u;
    for (int k = 0; k < 400; ++k) {
        rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5;
        const std::string s = inputBytes(rng % 200000u);
        assert(arc::md5(s) == arc_ref::md5(s));
    }

    // ---- base64: RFC 4648 section 10 -------------------------------------------------------------
    const struct { const char* in; const char* out; } rfc[] = {
        {"", ""}, {"f", "Zg=="}, {"fo", "Zm8="}, {"foo", "Zm9v"},
        {"foob", "Zm9vYg=="}, {"fooba", "Zm9vYmE="}, {"foobar", "Zm9vYmFy"}};
    for (const auto& r : rfc) {
        assert(arc::base64_encode(r.in) == r.out);
        auto d = arc::base64_decode(r.out);
        assert(d && *d == r.in);
    }

    // ---- base64: all 2^24 blocks (the domain of base64_block_roundtrip) ----------------------------
    for (std::uint32_t n = 0; n < (1u << 24); ++n) {
        const char in[3] = {static_cast<char>(n >> 16), static_cast<char>(n >> 8), static_cast<char>(n)};
        const std::string e = arc::base64_encode(std::string_view(in, 3));
        assert(e.size() == 4);
        assert(e[0] == kAlpha[(n >> 18) & 63] && e[1] == kAlpha[(n >> 12) & 63] &&
               e[2] == kAlpha[(n >> 6) & 63] && e[3] == kAlpha[n & 63]);
        const auto d = arc::base64_decode(e);
        assert(d && d->size() == 3 && (*d)[0] == in[0] && (*d)[1] == in[1] && (*d)[2] == in[2]);
    }
    // ---- all tails (rem1, rem2 theorems) -----------------------------------------------------------
    for (int a = 0; a < 256; ++a) {
        const char one[1] = {static_cast<char>(a)};
        const std::string e = arc::base64_encode(std::string_view(one, 1));
        assert(e.size() == 4 && e[2] == '=' && e[3] == '=');
        assert(arc::base64_decode(e).value() == std::string(one, 1));
        for (int b = 0; b < 256; ++b) {
            const char two[2] = {static_cast<char>(a), static_cast<char>(b)};
            const std::string e2 = arc::base64_encode(std::string_view(two, 2));
            assert(e2.size() == 4 && e2[3] == '=');
            assert(arc::base64_decode(e2).value() == std::string(two, 2));
        }
    }
    // ---- all lengths 0..300 round-trip -------------------------------------------------------------
    for (std::uint32_t n = 0; n <= 300; ++n) {
        const std::string s = inputBytes(n);
        assert(arc::base64_decode(arc::base64_encode(s)).value() == s);
    }

    // ---- documented behaviour of the decoder (characterisation, not a theorem) ----------------------
    assert(!arc::base64_decode("Zm9v*").has_value());           // a non-alphabet character is rejected
    assert(arc::base64_decode("Zm9v\nYmFy").value() == "foobar"); // whitespace is skipped
    assert(arc::base64_decode("Zg==Zm9v").value() == "f");       // everything after the first '=' is ignored
    // The shipped functions against the pre-optimisation reference: 400000 random encodes and decodes (valid text, spaces,
    // newlines, padding in the middle, invalid bytes), identical results every time.
    {
        std::mt19937 rng(3);
        const char* pool = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        for (int it = 0; it < 400000; ++it) {
            std::string in(rng() % 70, '\0');
            for (auto& c : in) c = static_cast<char>(rng());
            assert(arc::base64_encode(in) == base64_ref::ref_encode(in));
            std::string d;
            const size_t dl = rng() % 90;
            for (size_t i = 0; i < dl; ++i) {
                const unsigned r = rng() % 100;
                d.push_back(r < 80 ? pool[rng() % 64] : r < 85 ? ' ' : r < 89 ? '\n' : r < 93 ? '=' : r < 97 ? static_cast<char>(rng()) : '-');
            }
            const auto a = arc::base64_decode(d), b = base64_ref::ref_decode(d);
            assert(a.has_value() == b.has_value());
            if (a) assert(*a == *b);
        }
    }
    std::puts("md5_base64_test: ok");
    return 0;
}
