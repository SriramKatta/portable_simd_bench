#include "kernels/stencil5_mdspan/stencil5_mdspan.hpp"
#include "kernels/mdspan.hpp"

#include "kernels/simd_isa.hpp"

namespace kernels
{
    // Full vectors along each row, then a scalar remainder.
    void stencil5_mdspan(backends::simd_intrinsics, double *RESTRICT_KW dst, const double *RESTRICT_KW src, std::size_t rows, std::size_t cols, double c_center, double c_neighbor)
    {
        const const_grid2d s(src, rows, cols);
        const grid2d d(dst, rows, cols);
        if (s.extent(0) < 3 || s.extent(1) < 3)
        {
            return;
        }
        const std::size_t lanes = simd_isa::lanes();
        const simd_isa::vec cc = simd_isa::set1(c_center);
        const simd_isa::vec cn = simd_isa::set1(c_neighbor);
        for (std::size_t i = 1; i < s.extent(0) - 1; ++i)
        {
            std::size_t j = 1;
            for (; j + lanes <= s.extent(1) - 1; j += lanes)
            {
                const simd_isa::vec north_v = simd_isa::loadu(&s(i - 1, j));
                const simd_isa::vec south_v = simd_isa::loadu(&s(i + 1, j));
                const simd_isa::vec west_v = simd_isa::loadu(&s(i, j - 1));
                const simd_isa::vec east_v = simd_isa::loadu(&s(i, j + 1));
                const simd_isa::vec mid_v = simd_isa::loadu(&s(i, j));
                const simd_isa::vec sum = simd_isa::add(simd_isa::add(north_v, south_v), simd_isa::add(west_v, east_v));
                simd_isa::storeu(&d(i, j), simd_isa::fmadd(cc, mid_v, simd_isa::mul(cn, sum)));
            }
            for (; j < s.extent(1) - 1; ++j)
            {
                d(i, j) = c_center * s(i, j) + c_neighbor * ((s(i - 1, j) + s(i + 1, j)) + (s(i, j - 1) + s(i, j + 1)));
            }
        }
    }
}
