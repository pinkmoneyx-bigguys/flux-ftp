#pragma once

#include <cstdint>

// The payload of Flux FTP's setup: appended to the stub, after its last byte.
//
//   header   "FLUXPAK1", u32 file count, u64 total unpacked size
//   files    for each: u16 path length, the path (UTF-8, '/' between folders), u64 size,
//            u64 packed size, u8 method (0 stored, 1 LZMS), then the packed bytes
//   trailer  u64 offset of the header in the file, "FLUXEND!"
//
// LZMS is Windows' own (the Compression API, Windows 8 and later), so the stub needs no library to unpack it.
namespace FluxPayload
{
    inline constexpr char MAGIC[8] = {'F', 'L', 'U', 'X', 'P', 'A', 'K', '1'};
    inline constexpr char END[8] = {'F', 'L', 'U', 'X', 'E', 'N', 'D', '!'};
    inline constexpr std::uint8_t STORED = 0;
    inline constexpr std::uint8_t LZMS = 1;
    inline constexpr int TRAILER_SIZE = 16;
}
