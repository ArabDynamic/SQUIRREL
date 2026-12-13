#include "SquirrelEngine.h"

#if defined(__ARM_NEON)
#include <arm_neon.h>
#endif
#include <fcntl.h>
#include <copyfile.h>
#include <cerrno>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

namespace {

inline double ticks_to_microseconds(uint64_t elapsed) {
    static mach_timebase_info_data_t tb = {0, 0};
    if (tb.denom == 0) {
        mach_timebase_info(&tb);
    }
    return (static_cast<double>(elapsed) * static_cast<double>(tb.numer) / static_cast<double>(tb.denom)) / 1000.0;
}

inline uint8_t ascii_lower(uint8_t c) {
    return (c >= 'A' && c <= 'Z') ? static_cast<uint8_t>(c + 32) : c;
}

#if defined(__ARM_NEON)
// NEON 128-bit horizontal sum of uint8 lanes
inline uint32_t neon_hsum_u8(uint8x16_t v) {
    uint16x8_t p1 = vpaddlq_u8(v);
    uint32x4_t p2 = vpaddlq_u16(p1);
    uint64x2_t p3 = vpaddlq_u32(p2);
    return static_cast<uint32_t>(vgetq_lane_u64(p3, 0) + vgetq_lane_u64(p3, 1));
}
#endif

// Convert UTF-16 LE or BE to UTF-8 cleanly
std::string decode_utf16_to_utf8(const uint8_t* data, size_t len, bool big_endian) {
    std::string out;
    out.reserve(len);
    size_t i = 0;
    while (i + 1 < len) {
        uint16_t w1 = big_endian
            ? static_cast<uint16_t>((data[i] << 8) | data[i + 1])
            : static_cast<uint16_t>(data[i] | (data[i + 1] << 8));
        i += 2;
        uint32_t cp = w1;
        if (w1 >= 0xD800 && w1 <= 0xDBFF && i + 1 < len) {
            uint16_t w2 = big_endian
                ? static_cast<uint16_t>((data[i] << 8) | data[i + 1])
                : static_cast<uint16_t>(data[i] | (data[i + 1] << 8));
            if (w2 >= 0xDC00 && w2 <= 0xDFFF) {
                cp = 0x10000 + (((w1 - 0xD800) << 10) | (w2 - 0xDC00));
                i += 2;
            }
        }
        if (cp < 0x80) {
            out.push_back(static_cast<char>(cp));
        } else if (cp < 0x800) {
            out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else if (cp < 0x10000) {
            out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else {
            out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        }
    }
    return out;
}

bool is_valid_utf8(const uint8_t* s, size_t len) {
    size_t i = 0;
#if defined(__ARM_NEON)
    const uint8x16_t hi_mask = vdupq_n_u8(0x80);
    while (i + 16 <= len) {
        uint8x16_t chunk = vld1q_u8(s + i);
        // Fast NEON ASCII bypass: if all 16 bytes < 0x80, advance 16 immediately
        if (vmaxvq_u8(vandq_u8(chunk, hi_mask)) == 0) {
            i += 16;
            continue;
        }
        break;
    }
#endif
    while (i < len) {
        uint8_t c = s[i];
        if (c < 0x80) {
            i += 1;
        } else if ((c & 0xE0) == 0xC0) {
            if (i + 1 >= len || (s[i + 1] & 0xC0) != 0x80 || c < 0xC2) return false;
            i += 2;
        } else if ((c & 0xF0) == 0xE0) {
            if (i + 2 >= len || (c == 0xE0 && s[i+1] < 0xA0) || (c == 0xED && s[i+1] >= 0xA0) || (s[i + 1] & 0xC0) != 0x80 || (s[i + 2] & 0xC0) != 0x80) return false;
            i += 3;
        } else if ((c & 0xF8) == 0xF0) {
            if (i + 3 >= len || (c == 0xF0 && s[i+1] < 0x90) || (c == 0xF4 && s[i+1] >= 0x90) || (s[i + 1] & 0xC0) != 0x80 || (s[i + 2] & 0xC0) != 0x80 || (s[i + 3] & 0xC0) != 0x80 || c > 0xF4) return false;
            i += 4;
        } else {
            return false;
        }
    }
    return true;
}

std::string format_hex_preview(const uint8_t* bytes, size_t len) {
    static const char hex[] = "0123456789ABCDEF";
    const size_t cap = std::min<size_t>(len, 65536);
    std::string out;
    out.reserve(cap * 4 + 256);
    out += "// [SQUIRREL Binary Inspector — Safe Hex View (First ";
    out += std::to_string(cap);
    out += " of ";
    out += std::to_string(len);
    out += " bytes)]\n";
    for (size_t row = 0; row < cap; row += 16) {
        char addr[16];
        std::snprintf(addr, sizeof(addr), "%08zX  ", row);
        out += addr;
        for (size_t col = 0; col < 16; ++col) {
            if (row + col < cap) {
                uint8_t b = bytes[row + col];
                out.push_back(hex[b >> 4]);
                out.push_back(hex[b & 0x0F]);
                out.push_back(' ');
            } else {
                out += "   ";
            }
            if (col == 7) out.push_back(' ');
        }
        out += " |";
        for (size_t col = 0; col < 16 && row + col < cap; ++col) {
            uint8_t b = bytes[row + col];
            out.push_back((b >= 32 && b < 127) ? static_cast<char>(b) : '.');
        }
        out += "|\n";
    }
    return out;
}

uint32_t pack_rgba(uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
    return static_cast<uint32_t>(r)
        | (static_cast<uint32_t>(g) << 8)
        | (static_cast<uint32_t>(b) << 16)
        | (static_cast<uint32_t>(a) << 24);
}

} // namespace

extern "C" {

double sq_cpp_now_microseconds(void) {
    return ticks_to_microseconds(mach_absolute_time());
}

uint64_t sq_cpp_process_footprint_bytes(void) {
    task_vm_info_data_t vm_info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    kern_return_t kr = task_info(mach_task_self(), TASK_VM_INFO, reinterpret_cast<task_info_t>(&vm_info), &count);
    if (kr == KERN_SUCCESS && vm_info.phys_footprint > 0) {
        return static_cast<uint64_t>(vm_info.phys_footprint);
    }
    mach_task_basic_info_data_t basic_info;
    mach_msg_type_number_t bcount = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, reinterpret_cast<task_info_t>(&basic_info), &bcount) == KERN_SUCCESS) {
        return static_cast<uint64_t>(basic_info.resident_size);
    }
    return 0;
}

SquirrelTextMetrics sq_cpp_neon_analyze_utf8(const uint8_t* utf8_ptr, size_t utf8_len) {
    const uint64_t t0 = mach_absolute_time();
    SquirrelTextMetrics m{};
    m.byte_count = utf8_len;
    m.line_count = 1;
    m.encoding = SQ_ENC_UTF8;
    m.line_ending = SQ_EOL_LF;

    if (!utf8_ptr || utf8_len == 0) {
        m.scan_microseconds = ticks_to_microseconds(mach_absolute_time() - t0);
        return m;
    }

    size_t i = 0;
    uint64_t newlines = 0;
    uint64_t crs = 0;
    uint64_t continuations = 0;

#if defined(__ARM_NEON)
    // ARM64 NEON 128-bit parallel scan for '\n' and UTF-8 continuation bytes (0b10xxxxxx)
    const uint8x16_t v_nl       = vdupq_n_u8('\n');
    const uint8x16_t v_cr       = vdupq_n_u8('\r');
    const uint8x16_t v_cont_msk = vdupq_n_u8(0xC0);
    const uint8x16_t v_cont_val = vdupq_n_u8(0x80);
    const uint8x16_t v_one      = vdupq_n_u8(1);

    while (i + 16 <= utf8_len) {
        uint8x16_t chunk = vld1q_u8(utf8_ptr + i);
        uint8x16_t eq_nl = vandq_u8(vceqq_u8(chunk, v_nl), v_one);
        uint8x16_t eq_cr = vandq_u8(vceqq_u8(chunk, v_cr), v_one);
        uint8x16_t is_cont = vandq_u8(vceqq_u8(vandq_u8(chunk, v_cont_msk), v_cont_val), v_one);

        newlines += neon_hsum_u8(eq_nl);
        crs += neon_hsum_u8(eq_cr);
        continuations += neon_hsum_u8(is_cont);
        i += 16;
    }
#endif

    for (; i < utf8_len; ++i) {
        uint8_t b = utf8_ptr[i];
        if (b == '\n') newlines++;
        if (b == '\r') crs++;
        if ((b & 0xC0) == 0x80) continuations++;
    }

    // Lightweight word count & Arabic/RTL Unicode range check (0xD8..0xDB in UTF-8 leading byte)
    uint64_t words = 0;
    bool in_word = false;
    bool has_rtl = false;
    for (size_t k = 0; k < utf8_len; ++k) {
        uint8_t b = utf8_ptr[k];
        if (b >= 0xD8 && b <= 0xDB) {
            has_rtl = true;
        }
        bool ws = (b == ' ' || b == '\n' || b == '\t' || b == '\r');
        if (!ws && !in_word) {
            words++;
            in_word = true;
        } else if (ws) {
            in_word = false;
        }
    }

    m.line_count = newlines + 1;
    m.word_count = words;
    m.utf8_char_count = utf8_len - continuations;
    m.has_rtl_chars = has_rtl ? 1 : 0;
    if (crs > 0 && newlines > 0) {
        m.line_ending = SQ_EOL_CRLF;
    } else if (crs > 0 && newlines == 0) {
        m.line_ending = SQ_EOL_CR;
        m.line_count = crs + 1;
    }
    m.scan_microseconds = ticks_to_microseconds(mach_absolute_time() - t0);
    return m;
}

bool sq_cpp_load_file_fast(const char* path_utf8, SquirrelMmapBuffer* out_buf) {
    if (!path_utf8 || !out_buf) return false;
    std::memset(out_buf, 0, sizeof(SquirrelMmapBuffer));
    const uint64_t t0 = mach_absolute_time();

    int fd = ::open(path_utf8, O_RDONLY | O_NONBLOCK);
    if (fd < 0) return false;

    struct stat st{};
    if (::fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
        ::close(fd);
        return false;
    }

    const size_t file_size = static_cast<size_t>(st.st_size);
    if (file_size == 0) {
        ::close(fd);
        out_buf->normalized_utf8 = static_cast<uint8_t*>(std::calloc(1, 1));
        out_buf->utf8_len = 0;
        out_buf->metrics = sq_cpp_neon_analyze_utf8(nullptr, 0);
        out_buf->language = sq_rust_detect_language(path_utf8, nullptr, 0);
        out_buf->load_microseconds = ticks_to_microseconds(mach_absolute_time() - t0);
        return true;
    }

    void* mapped = ::mmap(nullptr, file_size, PROT_READ, MAP_PRIVATE, fd, 0);
    ::close(fd);
    if (mapped == MAP_FAILED) return false;
    ::madvise(mapped, file_size, MADV_SEQUENTIAL);

    const auto* raw = static_cast<const uint8_t*>(mapped);
    SquirrelEncoding detected_enc = SQ_ENC_UTF8;
    std::string decoded;
    const uint8_t* src_ptr = raw;
    size_t src_len = file_size;

    // BOM & encoding detection
    if (file_size >= 3 && raw[0] == 0xEF && raw[1] == 0xBB && raw[2] == 0xBF) {
        detected_enc = SQ_ENC_UTF8_BOM;
        src_ptr = raw + 3;
        src_len = file_size - 3;
    } else if (file_size >= 2 && raw[0] == 0xFF && raw[1] == 0xFE) {
        detected_enc = SQ_ENC_UTF16_LE;
        decoded = decode_utf16_to_utf8(raw + 2, file_size - 2, false);
        src_ptr = reinterpret_cast<const uint8_t*>(decoded.data());
        src_len = decoded.size();
    } else if (file_size >= 2 && raw[0] == 0xFE && raw[1] == 0xFF) {
        detected_enc = SQ_ENC_UTF16_BE;
        decoded = decode_utf16_to_utf8(raw + 2, file_size - 2, true);
        src_ptr = reinterpret_cast<const uint8_t*>(decoded.data());
        src_len = decoded.size();
    } else {
        // Binary payloads can start after a long textual header.
        if (std::memchr(raw, 0, file_size) != nullptr) {
            detected_enc = SQ_ENC_BINARY;
            decoded = format_hex_preview(raw, file_size);
            src_ptr = reinterpret_cast<const uint8_t*>(decoded.data());
            src_len = decoded.size();
        } else if (!is_valid_utf8(raw, file_size)) {
            // Latin-1 / single-byte lossless widen to UTF-8 so every legacy text file opens cleanly
            detected_enc = SQ_ENC_LATIN1;
            decoded.reserve(file_size + file_size / 4);
            for (size_t i = 0; i < file_size; ++i) {
                uint8_t c = raw[i];
                if (c < 0x80) {
                    decoded.push_back(static_cast<char>(c));
                } else {
                    decoded.push_back(static_cast<char>(0xC0 | (c >> 6)));
                    decoded.push_back(static_cast<char>(0x80 | (c & 0x3F)));
                }
            }
            src_ptr = reinterpret_cast<const uint8_t*>(decoded.data());
            src_len = decoded.size();
        }
    }

    // A malformed Unicode stream must not become editable replacement characters.
    if (((detected_enc == SQ_ENC_UTF16_LE || detected_enc == SQ_ENC_UTF16_BE) && (file_size & 1)) ||
        ((detected_enc == SQ_ENC_UTF8_BOM || detected_enc == SQ_ENC_UTF16_LE || detected_enc == SQ_ENC_UTF16_BE)
         && (std::memchr(src_ptr, 0, src_len) != nullptr || !is_valid_utf8(src_ptr, src_len)))) {
        detected_enc = SQ_ENC_BINARY;
        decoded = format_hex_preview(raw, file_size);
        src_ptr = reinterpret_cast<const uint8_t*>(decoded.data());
        src_len = decoded.size();
    }

    // Normalize CRLF / standalone CR to LF in single fast pass for Cocoa NSTextView consistency
    uint8_t* out_mem = static_cast<uint8_t*>(std::malloc(src_len + 1));
    if (!out_mem) {
        ::munmap(mapped, file_size);
        return false;
    }

    SquirrelLineEnding orig_eol = SQ_EOL_LF;
    unsigned endings = 0;
    size_t w = 0;
    for (size_t r = 0; r < src_len; ++r) {
        uint8_t b = src_ptr[r];
        if (b == '\r') {
            if (r + 1 < src_len && src_ptr[r + 1] == '\n') {
                orig_eol = SQ_EOL_CRLF;
                ++r;
            } else {
                orig_eol = SQ_EOL_CR;
            }
            endings |= 1u << orig_eol;
            out_mem[w++] = '\n';
        } else {
            if (b == '\n') endings |= 1;
            out_mem[w++] = b;
        }
    }
    out_mem[w] = 0;

    out_buf->language = sq_rust_detect_language(path_utf8, out_mem, std::min<size_t>(w, 256));
    ::munmap(mapped, file_size);

    out_buf->normalized_utf8 = out_mem;
    out_buf->utf8_len = w;
    out_buf->metrics = sq_cpp_neon_analyze_utf8(out_mem, w);
    out_buf->metrics.byte_count = file_size;
    out_buf->metrics.encoding = static_cast<uint8_t>(detected_enc);
    out_buf->metrics.line_ending = (endings & (endings - 1)) ? SQ_EOL_MIXED : static_cast<uint8_t>(orig_eol);
    out_buf->metrics.is_binary = (detected_enc == SQ_ENC_BINARY) ? 1 : 0;
    out_buf->load_microseconds = ticks_to_microseconds(mach_absolute_time() - t0);
    return true;
}

void sq_cpp_free_buffer(SquirrelMmapBuffer* buf) {
    if (buf && buf->normalized_utf8) {
        std::free(buf->normalized_utf8);
        buf->normalized_utf8 = nullptr;
        buf->utf8_len = 0;
    }
}

bool sq_cpp_save_file_atomic(
    const char* path_utf8,
    const uint8_t* utf8_ptr,
    size_t utf8_len,
    uint8_t line_ending,
    uint8_t add_utf8_bom
) {
    if (!path_utf8 || line_ending > SQ_EOL_CR || (!utf8_ptr && utf8_len > 0)) return false;

    char resolved[PATH_MAX];
    const bool exists = ::realpath(path_utf8, resolved) != nullptr;
    if (!exists && errno != ENOENT) return false;
    std::string target(exists ? resolved : path_utf8);
    struct stat before{};
    if (exists && (::stat(target.c_str(), &before) != 0 || !S_ISREG(before.st_mode)
        || ::access(target.c_str(), W_OK) != 0)) return false;
    if (!exists && ::lstat(target.c_str(), &before) == 0) return false;
    const auto slash = target.find_last_of('/');
    std::string tmp = target.substr(0, slash + 1) + ".squirrel.XXXXXX";
    int fd = ::mkstemp(tmp.data());
    if (fd < 0) return false;
    auto write_all = [fd](const uint8_t* bytes, size_t size) {
        while (size) {
            const auto n = ::write(fd, bytes, std::min<size_t>(size, 1024 * 1024));
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) return false;
            bytes += n;
            size -= n;
        }
        return true;
    };
    const uint8_t bom[] = {0xef, 0xbb, 0xbf};
    bool ok = !add_utf8_bom || write_all(bom, sizeof(bom));
    if (ok && line_ending == SQ_EOL_LF) {
        ok = write_all(utf8_ptr, utf8_len);
    } else if (ok) {
        uint8_t block[65536];
        size_t used = 0;
        for (size_t i = 0; i < utf8_len && ok; ++i) {
            if (used + 2 > sizeof(block)) {
                ok = write_all(block, used);
                used = 0;
            }
            if (utf8_ptr[i] != '\n') block[used++] = utf8_ptr[i];
            else {
                block[used++] = '\r';
                if (line_ending == SQ_EOL_CRLF) block[used++] = '\n';
            }
        }
        if (ok) ok = write_all(block, used);
    }
    if (ok && exists) {
        int original = ::open(target.c_str(), O_RDONLY | O_NOFOLLOW | O_NONBLOCK);
        ok = original >= 0 &&
            ::fcopyfile(original, fd, nullptr, COPYFILE_XATTR | COPYFILE_ACL) == 0 &&
            ::fchmod(fd, before.st_mode & 0777) == 0;
        if (original >= 0) ::close(original);
    }
    if (ok) ok = ::fsync(fd) == 0;
    if (::close(fd) != 0) ok = false;
    if (ok && exists) {
        struct stat current{};
        ok = ::lstat(target.c_str(), &current) == 0 &&
             current.st_dev == before.st_dev && current.st_ino == before.st_ino &&
             current.st_size == before.st_size &&
             current.st_ctimespec.tv_sec == before.st_ctimespec.tv_sec &&
             current.st_ctimespec.tv_nsec == before.st_ctimespec.tv_nsec &&
             ::rename(tmp.c_str(), target.c_str()) == 0;
    } else if (ok) {
        ok = ::renamex_np(tmp.c_str(), target.c_str(), RENAME_EXCL) == 0;
    }
    if (!ok) ::unlink(tmp.c_str());
    return ok;
}

size_t sq_cpp_neon_search_utf16(
    const uint8_t* haystack_utf8,
    size_t haystack_len,
    const uint8_t* needle_utf8,
    size_t needle_len,
    bool case_insensitive,
    uint32_t* out_utf16_starts,
    uint32_t* out_utf16_lengths,
    size_t max_matches
) {
    if (!haystack_utf8 || !needle_utf8 || needle_len == 0 || haystack_len < needle_len || max_matches == 0) {
        return 0;
    }

    // Calculate UTF-16 length of needle
    uint32_t needle_u16_len = 0;
    for (size_t k = 0; k < needle_len;) {
        uint8_t b = needle_utf8[k];
        if (b < 0x80) { needle_u16_len += 1; k += 1; }
        else if ((b & 0xE0) == 0xC0) { needle_u16_len += 1; k += 2; }
        else if ((b & 0xF0) == 0xE0) { needle_u16_len += 1; k += 3; }
        else if ((b & 0xF8) == 0xF0) { needle_u16_len += 2; k += 4; }
        else { needle_u16_len += 1; k += 1; }
    }

    size_t found = 0;
    size_t last_byte = 0;
    uint32_t running_u16 = 0;

    auto advance_u16 = [&](size_t target_byte) {
        while (last_byte < target_byte) {
            uint8_t b = haystack_utf8[last_byte];
            if (b < 0x80) { running_u16 += 1; last_byte += 1; }
            else if ((b & 0xE0) == 0xC0) { running_u16 += 1; last_byte += 2; }
            else if ((b & 0xF0) == 0xE0) { running_u16 += 1; last_byte += 3; }
            else if ((b & 0xF8) == 0xF0) { running_u16 += 2; last_byte += 4; }
            else { running_u16 += 1; last_byte += 1; }
        }
    };

    size_t i = 0;
    const size_t limit = haystack_len - needle_len;
#if defined(__ARM_NEON)
    const uint8_t first_lo = case_insensitive ? ascii_lower(needle_utf8[0]) : needle_utf8[0];
    const uint8_t first_hi = (case_insensitive && first_lo >= 'a' && first_lo <= 'z')
        ? static_cast<uint8_t>(first_lo - 32)
        : first_lo;

    const uint8x16_t v_lo = vdupq_n_u8(first_lo);
    const uint8x16_t v_hi = vdupq_n_u8(first_hi);

    while (i + 16 <= limit && found < max_matches) {
        uint8x16_t block = vld1q_u8(haystack_utf8 + i);
        uint8x16_t hit = vorrq_u8(vceqq_u8(block, v_lo), vceqq_u8(block, v_hi));
        if (vmaxvq_u8(hit) == 0) {
            i += 16;
            continue;
        }
        for (size_t lane = 0; lane < 16 && (i + lane) <= limit && found < max_matches; ++lane) {
            size_t pos = i + lane;
            uint8_t c0 = case_insensitive ? ascii_lower(haystack_utf8[pos]) : haystack_utf8[pos];
            if (c0 != first_lo) continue;

            bool match = true;
            for (size_t j = 1; j < needle_len; ++j) {
                uint8_t a = haystack_utf8[pos + j];
                uint8_t b = needle_utf8[j];
                if (case_insensitive) {
                    a = ascii_lower(a);
                    b = ascii_lower(b);
                }
                if (a != b) {
                    match = false;
                    break;
                }
            }
            if (match) {
                advance_u16(pos);
                if (out_utf16_starts) out_utf16_starts[found] = running_u16;
                if (out_utf16_lengths) out_utf16_lengths[found] = needle_u16_len;
                found++;
            }
        }
        i += 16;
    }

#endif
    for (; i <= limit && found < max_matches; ++i) {
        bool match = true;
        for (size_t j = 0; j < needle_len; ++j) {
            uint8_t a = haystack_utf8[i + j];
            uint8_t b = needle_utf8[j];
            if (case_insensitive) {
                a = ascii_lower(a);
                b = ascii_lower(b);
            }
            if (a != b) {
                match = false;
                break;
            }
        }
        if (match) {
            advance_u16(i);
            if (out_utf16_starts) out_utf16_starts[found] = running_u16;
            if (out_utf16_lengths) out_utf16_lengths[found] = needle_u16_len;
            found++;
        }
    }

    return found;
}

size_t sq_cpp_pack_metal_minimap(
    const uint8_t* utf8_ptr,
    size_t utf8_len,
    uint8_t grammar_family,
    bool dark_mode,
    uint32_t active_line_zero_based,
    const uint8_t* search_needle,
    size_t search_needle_len,
    SquirrelMinimapInstance* out_instances,
    size_t max_instances
) {
    if (!out_instances || max_instances == 0) return 0;
    if (!utf8_ptr || utf8_len == 0) {
        out_instances[0] = SquirrelMinimapInstance{0.0f, 0.1f, pack_rgba(120, 130, 145, 90), 2u};
        return 1;
    }

    size_t count = 0;
    size_t pos = 0;
    uint32_t line_idx = 0;

    while (pos < utf8_len && count < max_instances) {
        size_t line_start = pos;
        while (pos < utf8_len && utf8_ptr[pos] != '\n') {
            pos++;
        }
        size_t line_end = pos;
        if (pos < utf8_len && utf8_ptr[pos] == '\n') {
            pos++;
        }

        size_t indent = 0;
        size_t cur = line_start;
        while (cur < line_end && (utf8_ptr[cur] == ' ' || utf8_ptr[cur] == '\t')) {
            indent += (utf8_ptr[cur] == '\t') ? 4 : 1;
            cur++;
        }

        const size_t content_len = (line_end > cur) ? (line_end - cur) : 0;
        const float indent_norm = std::min(1.0f, static_cast<float>(indent) / 48.0f);
        const float length_norm = std::min(1.0f, static_cast<float>(content_len) / 96.0f);

        // Determine syntax tint of the line in O(1) from leading token
        uint32_t color = dark_mode ? pack_rgba(165, 175, 192, 165) : pack_rgba(85, 95, 112, 165);
        if (content_len > 0) {
            uint8_t c0 = utf8_ptr[cur];
            uint8_t c1 = (cur + 1 < line_end) ? utf8_ptr[cur + 1] : 0;
            if ((c0 == '/' && (c1 == '/' || c1 == '*')) || ((grammar_family == 4 || grammar_family == 8) && c0 == '#')) {
                color = dark_mode ? pack_rgba(106, 153, 85, 180) : pack_rgba(65, 130, 60, 180);
            } else if (c0 == '#' && grammar_family == 9) {
                color = dark_mode ? pack_rgba(255, 166, 87, 230) : pack_rgba(205, 95, 25, 225);
            } else if (c0 == '#' || c0 == '@') {
                color = dark_mode ? pack_rgba(210, 168, 255, 210) : pack_rgba(130, 80, 223, 210);
            } else if (c0 == '<') {
                color = dark_mode ? pack_rgba(126, 231, 135, 200) : pack_rgba(22, 125, 75, 200);
            } else if (c0 == '"' || c0 == '\'') {
                color = dark_mode ? pack_rgba(165, 214, 255, 200) : pack_rgba(15, 98, 185, 200);
            } else if (std::isalpha(c0)) {
                // Keyword / declaration cue (func, fn, struct, class, import, pub, def, let, const)
                if ((content_len >= 4 && (std::memcmp(utf8_ptr + cur, "func", 4) == 0 || std::memcmp(utf8_ptr + cur, "enum", 4) == 0)) ||
                    (content_len >= 3 && (std::memcmp(utf8_ptr + cur, "pub", 3) == 0 || std::memcmp(utf8_ptr + cur, "def", 3) == 0 || std::memcmp(utf8_ptr + cur, "let", 3) == 0 || std::memcmp(utf8_ptr + cur, "var", 3) == 0)) ||
                    (content_len >= 5 && (std::memcmp(utf8_ptr + cur, "class", 5) == 0 || std::memcmp(utf8_ptr + cur, "const", 5) == 0)) ||
                    (content_len >= 6 && (std::memcmp(utf8_ptr + cur, "struct", 6) == 0 || std::memcmp(utf8_ptr + cur, "import", 6) == 0)) ||
                    (content_len >= 2 && std::memcmp(utf8_ptr + cur, "fn", 2) == 0)) {
                    color = dark_mode ? pack_rgba(255, 123, 114, 225) : pack_rgba(207, 34, 46, 220);
                }
            }
        } else {
            color = pack_rgba(0, 0, 0, 0);
        }

        uint32_t flags = 0;
        if (line_idx == active_line_zero_based) {
            flags |= 2u;
        }
        if (search_needle && search_needle_len > 0 && (line_end - line_start) >= search_needle_len) {
            const size_t len_line = line_end - line_start;
            for (size_t s = 0; s + search_needle_len <= len_line; ++s) {
                bool ok = true;
                for (size_t j = 0; j < search_needle_len; ++j) {
                    if (ascii_lower(utf8_ptr[line_start + s + j]) != ascii_lower(search_needle[j])) {
                        ok = false;
                        break;
                    }
                }
                if (ok) {
                    flags |= 1u;
                    break;
                }
            }
        }

        out_instances[count++] = SquirrelMinimapInstance{indent_norm, length_norm, color, flags};
        line_idx++;
    }

    return count;
}

} // extern "C"
