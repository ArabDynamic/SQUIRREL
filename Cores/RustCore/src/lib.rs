pub mod formats;
pub mod lexer;
pub mod rope;

use std::ffi::CStr;
use std::os::raw::c_char;
use std::slice;

#[repr(C)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SquirrelTokenSpan {
    pub start: u32,
    pub length: u32,
    pub kind: u8,
    pub reserved0: u8,
    pub reserved1: u16,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct SquirrelLanguageSpec {
    pub name: [u8; 40],
    pub category: [u8; 28],
    pub grammar: u8,
    pub is_rich_import: u8,
    pub supports_rtl: u8,
    pub tab_width: u8,
}

pub struct SquirrelRopeHandle {
    inner: rope::PieceRope,
}

fn write_c_buf(dst: &mut [u8], src: &str) {
    dst.fill(0);
    let bytes = src.as_bytes();
    let n = bytes.len().min(dst.len().saturating_sub(1));
    dst[..n].copy_from_slice(&bytes[..n]);
}

#[no_mangle]
pub unsafe extern "C" fn sq_rust_detect_language(
    file_path_utf8: *const c_char,
    sample_bytes: *const u8,
    sample_len: usize,
) -> SquirrelLanguageSpec {
    let path_str = if file_path_utf8.is_null() {
        ""
    } else {
        CStr::from_ptr(file_path_utf8).to_str().unwrap_or("")
    };
    let sample = if sample_bytes.is_null() || sample_len == 0 {
        &[][..]
    } else {
        slice::from_raw_parts(sample_bytes, sample_len)
    };

    let info = formats::detect_format(path_str, sample);
    let mut spec = SquirrelLanguageSpec {
        name: [0; 40],
        category: [0; 28],
        grammar: info.grammar as u8,
        is_rich_import: u8::from(info.is_rich_import),
        supports_rtl: u8::from(info.supports_rtl),
        tab_width: info.tab_width,
    };
    write_c_buf(&mut spec.name, info.name);
    write_c_buf(&mut spec.category, info.category);
    spec
}

#[no_mangle]
pub extern "C" fn sq_rust_supported_format_count() -> usize {
    formats::FORMAT_CATALOG.len()
}

#[no_mangle]
pub unsafe extern "C" fn sq_rust_get_supported_format(
    index: usize,
    out_name: *mut c_char,
    name_cap: usize,
    out_extensions: *mut c_char,
    ext_cap: usize,
    out_grammar: *mut u8,
) -> bool {
    let Some(entry) = formats::FORMAT_CATALOG.get(index) else {
        return false;
    };
    if !out_name.is_null() && name_cap > 0 {
        let buf = slice::from_raw_parts_mut(out_name as *mut u8, name_cap);
        write_c_buf(buf, entry.name);
    }
    if !out_extensions.is_null() && ext_cap > 0 {
        let buf = slice::from_raw_parts_mut(out_extensions as *mut u8, ext_cap);
        let joined = entry.extensions.join(", ");
        write_c_buf(buf, &joined);
    }
    if !out_grammar.is_null() {
        *out_grammar = entry.grammar as u8;
    }
    true
}

#[no_mangle]
pub unsafe extern "C" fn sq_rust_lex_utf8_to_utf16_spans(
    utf8_ptr: *const u8,
    utf8_len: usize,
    grammar_family: u8,
    out_spans: *mut SquirrelTokenSpan,
    max_spans: usize,
) -> usize {
    if utf8_ptr.is_null() || out_spans.is_null() || utf8_len == 0 || max_spans == 0 {
        return 0;
    }
    let bytes = slice::from_raw_parts(utf8_ptr, utf8_len);
    let out = slice::from_raw_parts_mut(out_spans, max_spans);
    lexer::lex_slice_to_utf16(bytes, grammar_family, out)
}

#[no_mangle]
pub unsafe extern "C" fn sq_rust_rope_create(
    initial_utf8: *const u8,
    len: usize,
) -> *mut SquirrelRopeHandle {
    let slice = if initial_utf8.is_null() || len == 0 {
        &[][..]
    } else {
        slice::from_raw_parts(initial_utf8, len)
    };
    let handle = SquirrelRopeHandle {
        inner: rope::PieceRope::from_bytes(slice),
    };
    Box::into_raw(Box::new(handle))
}

#[no_mangle]
pub unsafe extern "C" fn sq_rust_rope_destroy(handle: *mut SquirrelRopeHandle) {
    if !handle.is_null() {
        drop(Box::from_raw(handle));
    }
}

#[no_mangle]
pub unsafe extern "C" fn sq_rust_rope_byte_len(handle: *const SquirrelRopeHandle) -> usize {
    if handle.is_null() {
        return 0;
    }
    (*handle).inner.byte_len()
}

#[no_mangle]
pub unsafe extern "C" fn sq_rust_rope_line_count(handle: *const SquirrelRopeHandle) -> usize {
    if handle.is_null() {
        return 1;
    }
    (*handle).inner.line_count()
}

#[no_mangle]
pub unsafe extern "C" fn sq_rust_rope_insert(
    handle: *mut SquirrelRopeHandle,
    byte_offset: usize,
    utf8_ptr: *const u8,
    len: usize,
) -> bool {
    if handle.is_null() || (utf8_ptr.is_null() && len > 0) {
        return false;
    }
    let data = if len == 0 {
        &[][..]
    } else {
        slice::from_raw_parts(utf8_ptr, len)
    };
    (*handle).inner.insert(byte_offset, data)
}

#[no_mangle]
pub unsafe extern "C" fn sq_rust_rope_delete(
    handle: *mut SquirrelRopeHandle,
    byte_offset: usize,
    byte_len: usize,
) -> bool {
    if handle.is_null() {
        return false;
    }
    (*handle).inner.delete(byte_offset, byte_len)
}
