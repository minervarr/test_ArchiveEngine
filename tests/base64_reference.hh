// SPDX-License-Identifier: AGPL-3.0-only
// Verbatim copy of arc::base64_encode / arc::base64_decode as they were before the table-write / four-character fast paths
// (src-archive-engine/core/util/src/base64.cc). md5_base64_test compares the shipped functions against it on random input.
#pragma once
#include <array>
#include <cctype>
#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
namespace base64_ref {
constexpr char kRefAlphabet[] =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

std::array<std::int8_t, 256> ref_reverse_table() {
    std::array<std::int8_t, 256> table{};
    table.fill(-1);
    for (int i = 0; i < 64; ++i) {
        table[static_cast<unsigned char>(kRefAlphabet[i])] = static_cast<std::int8_t>(i);
    }
    return table;
}

std::string ref_encode(std::string_view input) {
    std::string out;
    out.reserve((input.size() + 2) / 3 * 4);

    std::size_t i = 0;
    while (i + 3 <= input.size()) {
        std::uint32_t n = (static_cast<unsigned char>(input[i]) << 16) |
                          (static_cast<unsigned char>(input[i + 1]) << 8) |
                          static_cast<unsigned char>(input[i + 2]);
        out.push_back(kRefAlphabet[(n >> 18) & 63]);
        out.push_back(kRefAlphabet[(n >> 12) & 63]);
        out.push_back(kRefAlphabet[(n >> 6) & 63]);
        out.push_back(kRefAlphabet[n & 63]);
        i += 3;
    }

    std::size_t rem = input.size() - i;
    if (rem == 1) {
        std::uint32_t n = static_cast<unsigned char>(input[i]) << 16;
        out.push_back(kRefAlphabet[(n >> 18) & 63]);
        out.push_back(kRefAlphabet[(n >> 12) & 63]);
        out.append("==");
    } else if (rem == 2) {
        std::uint32_t n = (static_cast<unsigned char>(input[i]) << 16) |
                          (static_cast<unsigned char>(input[i + 1]) << 8);
        out.push_back(kRefAlphabet[(n >> 18) & 63]);
        out.push_back(kRefAlphabet[(n >> 12) & 63]);
        out.push_back(kRefAlphabet[(n >> 6) & 63]);
        out.push_back('=');
    }
    return out;
}

std::optional<std::string> ref_decode(std::string_view input) {
    static const std::array<std::int8_t, 256> kReverse = ref_reverse_table();

    std::string out;
    out.reserve(input.size() / 4 * 3);

    std::uint32_t buffer = 0;
    int bits = 0;
    for (char ch : input) {
        unsigned char c = static_cast<unsigned char>(ch);
        if (std::isspace(c)) continue;
        if (c == '=') break; // padding: remaining chars are ignored
        std::int8_t v = kReverse[c];
        if (v < 0) return std::nullopt;
        buffer = (buffer << 6) | static_cast<std::uint32_t>(v);
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            out.push_back(static_cast<char>((buffer >> bits) & 0xFF));
        }
    }
    return out;
}


} // namespace base64_ref
