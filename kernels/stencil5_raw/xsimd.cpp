#include "kernels/stencil5_raw/stencil5_raw.hpp"

#include <xsimd/xsimd.hpp>

namespace kernels
{
    // Full vectors along each row, then a scalar remainder.
    void stencil5_raw(backends::xsimd, double *RESTRICT_KW dst, const double *RESTRICT_KW src, std::size_t rows, std::size_t cols, double c_center, double c_neighbor)
    {
        if (rows < 3 || cols < 3)
        {
            return;
        }
        // backends::xsimd shares its name with the library namespace, so qualify with ::.
        using batch = ::xsimd::batch<double>;
        constexpr std::size_t lanes = batch::size;
        const batch cc(c_center);
        const batch cn(c_neighbor);
        for (std::size_t i = 1; i < rows - 1; ++i)
        {
            const double *north = src + (i - 1) * cols;
            const double *center = src + i * cols;
            const double *south = src + (i + 1) * cols;
            double *out = dst + i * cols;
            std::size_t j = 1;
            for (; j + lanes <= cols - 1; j += lanes)
            {
                const batch north_v = batch::load_unaligned(north + j);
                const batch south_v = batch::load_unaligned(south + j);
                const batch west_v = batch::load_unaligned(center + j - 1);
                const batch east_v = batch::load_unaligned(center + j + 1);
                const batch mid_v = batch::load_unaligned(center + j);
                const batch sum = (north_v + south_v) + (west_v + east_v);
                ::xsimd::fma(cc, mid_v, cn * sum).store_unaligned(out + j);
            }
            for (; j < cols - 1; ++j)
            {
                out[j] = c_center * center[j] + c_neighbor * ((north[j] + south[j]) + (center[j - 1] + center[j + 1]));
            }
        }
    }
}
