#include "kernels/stencil5_raw/stencil5_raw.hpp"

#include "hwy/highway.h"

// Static dispatch only: the target is whatever the compile flags enable.
HWY_BEFORE_NAMESPACE();
namespace kernels
{
    namespace hn = hwy::HWY_NAMESPACE;

    // Full vectors along each row, then a scalar remainder.
    void stencil5_raw(backends::highway, double *RESTRICT_KW dst, const double *RESTRICT_KW src, std::size_t rows, std::size_t cols, double c_center, double c_neighbor)
    {
        if (rows < 3 || cols < 3)
        {
            return;
        }
        const hn::ScalableTag<double> dt;
        const std::size_t lanes = hn::Lanes(dt);
        const auto cc = hn::Set(dt, c_center);
        const auto cn = hn::Set(dt, c_neighbor);
        for (std::size_t i = 1; i < rows - 1; ++i)
        {
            const double *north = src + (i - 1) * cols;
            const double *center = src + i * cols;
            const double *south = src + (i + 1) * cols;
            double *out = dst + i * cols;
            std::size_t j = 1;
            for (; j + lanes <= cols - 1; j += lanes)
            {
                const auto north_v = hn::LoadU(dt, north + j);
                const auto south_v = hn::LoadU(dt, south + j);
                const auto west_v = hn::LoadU(dt, center + j - 1);
                const auto east_v = hn::LoadU(dt, center + j + 1);
                const auto mid_v = hn::LoadU(dt, center + j);
                const auto sum = hn::Add(hn::Add(north_v, south_v), hn::Add(west_v, east_v));
                hn::StoreU(hn::MulAdd(cc, mid_v, hn::Mul(cn, sum)), dt, out + j);
            }
            for (; j < cols - 1; ++j)
            {
                out[j] = c_center * center[j] + c_neighbor * ((north[j] + south[j]) + (center[j - 1] + center[j + 1]));
            }
        }
    }
}
HWY_AFTER_NAMESPACE();
