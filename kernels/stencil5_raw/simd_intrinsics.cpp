#include "kernels/stencil5_raw/stencil5_raw.hpp"

#include "kernels/simd_isa.hpp"

namespace kernels
{
    // Full vectors along each row, then a scalar remainder.
    void stencil5_raw(backends::simd_intrinsics, double *RESTRICT_KW dst, const double *RESTRICT_KW src, std::size_t rows, std::size_t cols, double c_center, double c_neighbor)
    {
        if (rows < 3 || cols < 3)
        {
            return;
        }
        const std::size_t lanes = simd_isa::lanes();
        const simd_isa::vec cc = simd_isa::set1(c_center);
        const simd_isa::vec cn = simd_isa::set1(c_neighbor);
        for (std::size_t i = 1; i < rows - 1; ++i)
        {
            const double *north = src + (i - 1) * cols;
            const double *center = src + i * cols;
            const double *south = src + (i + 1) * cols;
            double *out = dst + i * cols;
            std::size_t j = 1;
            for (; j + lanes <= cols - 1; j += lanes)
            {
                const simd_isa::vec north_v = simd_isa::loadu(north + j);
                const simd_isa::vec south_v = simd_isa::loadu(south + j);
                const simd_isa::vec west_v = simd_isa::loadu(center + j - 1);
                const simd_isa::vec east_v = simd_isa::loadu(center + j + 1);
                const simd_isa::vec mid_v = simd_isa::loadu(center + j);
                const simd_isa::vec sum = simd_isa::add(simd_isa::add(north_v, south_v), simd_isa::add(west_v, east_v));
                simd_isa::storeu(out + j, simd_isa::fmadd(cc, mid_v, simd_isa::mul(cn, sum)));
            }
            for (; j < cols - 1; ++j)
            {
                out[j] = c_center * center[j] + c_neighbor * ((north[j] + south[j]) + (center[j - 1] + center[j + 1]));
            }
        }
    }
}
