/// Lightweight Piece-Buffer / Chunked Rope in Pure Rust for fast text mutations
pub struct PieceRope {
    chunks: Vec<Vec<u8>>,
    total_bytes: usize,
    total_lines: usize,
}

const TARGET_CHUNK_SIZE: usize = 4096;

impl PieceRope {
    pub fn from_bytes(data: &[u8]) -> Self {
        if data.is_empty() {
            return Self {
                chunks: vec![Vec::new()],
                total_bytes: 0,
                total_lines: 1,
            };
        }
        let mut chunks = Vec::with_capacity((data.len() / TARGET_CHUNK_SIZE) + 1);
        let mut total_lines = 1usize;
        for b in data {
            if *b == b'\n' {
                total_lines += 1;
            }
        }
        let mut pos = 0;
        while pos < data.len() {
            let mut end = (pos + TARGET_CHUNK_SIZE).min(data.len());
            // Keep UTF-8 codepoint boundaries intact across chunks
            while end < data.len() && (data[end] & 0b1100_0000) == 0b1000_0000 {
                end += 1;
            }
            chunks.push(data[pos..end].to_vec());
            pos = end;
        }
        Self {
            chunks,
            total_bytes: data.len(),
            total_lines,
        }
    }

    pub fn byte_len(&self) -> usize {
        self.total_bytes
    }

    pub fn line_count(&self) -> usize {
        self.total_lines
    }

    pub fn insert(&mut self, byte_offset: usize, data: &[u8]) -> bool {
        if byte_offset > self.total_bytes {
            return false;
        }
        if data.is_empty() {
            return true;
        }
        let added_newlines = data.iter().filter(|&&b| b == b'\n').count();
        let mut cursor = 0usize;
        for idx in 0..self.chunks.len() {
            let clen = self.chunks[idx].len();
            if byte_offset <= cursor + clen || idx + 1 == self.chunks.len() {
                let local = byte_offset.saturating_sub(cursor).min(clen);
                self.chunks[idx].splice(local..local, data.iter().copied());
                if self.chunks[idx].len() > TARGET_CHUNK_SIZE * 2 {
                    let mut mid = self.chunks[idx].len() / 2;
                    while mid < self.chunks[idx].len()
                        && (self.chunks[idx][mid] & 0b1100_0000) == 0b1000_0000
                    {
                        mid += 1;
                    }
                    let right = self.chunks[idx].split_off(mid);
                    if !right.is_empty() {
                        self.chunks.insert(idx + 1, right);
                    }
                }
                self.total_bytes += data.len();
                self.total_lines += added_newlines;
                return true;
            }
            cursor += clen;
        }
        false
    }

    pub fn delete(&mut self, byte_offset: usize, byte_len: usize) -> bool {
        if byte_offset + byte_len > self.total_bytes {
            return false;
        }
        if byte_len == 0 {
            return true;
        }
        let mut remaining = byte_len;
        let mut cursor = 0usize;
        let mut idx = 0usize;
        while idx < self.chunks.len() && remaining > 0 {
            let clen = self.chunks[idx].len();
            if byte_offset < cursor + clen {
                let local_start = byte_offset.saturating_sub(cursor);
                let take = remaining.min(clen - local_start);
                let removed_nl = self.chunks[idx][local_start..local_start + take]
                    .iter()
                    .filter(|&&b| b == b'\n')
                    .count();
                self.chunks[idx].drain(local_start..local_start + take);
                self.total_bytes -= take;
                self.total_lines = self.total_lines.saturating_sub(removed_nl).max(1);
                remaining -= take;
                if self.chunks[idx].is_empty() && self.chunks.len() > 1 {
                    self.chunks.remove(idx);
                    continue;
                }
            } else {
                cursor += clen;
            }
            idx += 1;
        }
        true
    }
}
