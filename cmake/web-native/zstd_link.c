#include "zstd.h"

/*
 * Keep only the Zstandard APIs used by the engine in the browser object.
 * This anchor is never called; its references make wasm-ld extract the needed
 * implementation objects from libzstd.a without whole-archiving unused
 * dictionary-training code into the final module.
 */
size_t kine_zstd_link_anchor(
    void *dst,
    size_t dst_capacity,
    const void *src,
    size_t src_size
) {
    size_t compressed = ZSTD_compress(dst, dst_capacity, src, src_size, 1);
    (void)ZSTD_decompress(dst, dst_capacity, src, src_size);
    (void)ZSTD_getFrameContentSize(src, src_size);
    (void)ZSTD_isError(compressed);
    (void)ZSTD_compressBound(src_size);
    (void)ZSTD_findFrameCompressedSize(src, src_size);
    return compressed;
}
