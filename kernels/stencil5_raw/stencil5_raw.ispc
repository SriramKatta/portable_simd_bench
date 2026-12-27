// Five-point stencil in ISPC over a row-major rows x cols grid of double; same contract as
// kernels::stencil5_raw (kernels/stencil5_raw/stencil5_raw.hpp).
//
// Notes, see kernels/stream/triad/triad.ispc for the background:
//  * The rows are walked one at a time (uniform), each interior row segment [1, cols - 1)
//    with foreach, in chunks of at most 2^30 elements so the foreach count fits an int32.
//  * Rows are addressed with raw uniform pointers (north, centre, south, out) advanced by
//    the chunk base, so the foreach index only offsets within a row. The build passes
//    --addressing=64 (cmake/ispc.cmake), so i * cols cannot overflow 32-bit arithmetic.
//  * foreach masks the tail of each row segment; the boundary columns and the guard zones
//    are checked in tests/test_stencil5_raw.cpp.
export void stencil5_raw_ispc(uniform double dst[], const uniform double src[], uniform uint64 rows,
                              uniform uint64 cols, uniform double c_center, uniform double c_neighbor)
{
    if (rows < 3 || cols < 3)
    {
        return;
    }
    const uniform uint64 chunk = 1 << 30;

    for (uniform uint64 i = 1; i < rows - 1; ++i)
    {
        uniform uint64 base = 1;
        while (base < cols - 1)
        {
            const uniform int32 count = (uniform int32)min(cols - 1 - base, chunk);
            const uniform double * uniform north = src + (i - 1) * cols + base;
            const uniform double * uniform center = src + i * cols + base;
            const uniform double * uniform south = src + (i + 1) * cols + base;
            uniform double * uniform out = dst + i * cols + base;

            foreach (j = 0 ... count)
            {
                out[j] = c_center * center[j] +
                         c_neighbor * ((north[j] + south[j]) + (center[j - 1] + center[j + 1]));
            }

            base += count;
        }
    }
}
