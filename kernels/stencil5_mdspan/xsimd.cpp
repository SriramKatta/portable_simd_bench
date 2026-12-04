#include "kernels/stencil5_mdspan/stencil5_mdspan.hpp"
#include "kernels/mdspan.hpp"

#include <xsimd/xsimd.hpp>

namespace kernels
{
    // Full vectors along each row, then a scalar remainder.
    void stencil5_mdspan(backends::xsimd, double *RESTRICT_KW dst, const double *RESTRICT_KW src, std::size_t rows, std::size_t cols, double c_center, double c_neighbor)
    {
        const const_grid2d s(src, rows, cols);
        const grid2d d(dst, rows, cols);
        if (s.extent(0) < 3 || s.extent(1) < 3)
        {
            return;
        }
        // backends::xsimd shares its name with the library namespace, so qualify with ::.
        using batch = ::xsimd::batch<double>;
        constexpr std::size_t lanes = batch::size;
        const batch cc(c_center);
        const batch cn(c_neighbor);
        for (std::size_t i = 1; i < s.extent(0) - 1; ++i)
        {
            std::size_t j = 1;
            for (; j + lanes <= s.extent(1) - 1; j += lanes)
            {
                const batch north_v = batch::load_unaligned(&s(i - 1, j));
                const batch south_v = batch::load_unaligned(&s(i + 1, j));
                const batch west_v = batch::load_unaligned(&s(i, j - 1));
                const batch east_v = batch::load_unaligned(&s(i, j + 1));
                const batch mid_v = batch::load_unaligned(&s(i, j));
                const batch sum = (north_v + south_v) + (west_v + east_v);
                ::xsimd::fma(cc, mid_v, cn * sum).store_unaligned(&d(i, j));
            }
            for (; j < s.extent(1) - 1; ++j)
            {
                d(i, j) = c_center * s(i, j) + c_neighbor * ((s(i - 1, j) + s(i + 1, j)) + (s(i, j - 1) + s(i, j + 1)));
            }
        }
    }
}
