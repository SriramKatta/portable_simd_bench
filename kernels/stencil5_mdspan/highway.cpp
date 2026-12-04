#include "kernels/stencil5_mdspan/stencil5_mdspan.hpp"
#include "kernels/mdspan.hpp"

#include "hwy/highway.h"

// Static dispatch only: the target is whatever the compile flags enable.
HWY_BEFORE_NAMESPACE();
namespace kernels
{
    namespace hn = hwy::HWY_NAMESPACE;

    // Full vectors along each row, then a scalar remainder.
    void stencil5_mdspan(backends::highway, double *RESTRICT_KW dst, const double *RESTRICT_KW src, std::size_t rows, std::size_t cols, double c_center, double c_neighbor)
    {
        const const_grid2d s(src, rows, cols);
        const grid2d d(dst, rows, cols);
        if (s.extent(0) < 3 || s.extent(1) < 3)
        {
            return;
        }
        const hn::ScalableTag<double> dt;
        const std::size_t lanes = hn::Lanes(dt);
        const auto cc = hn::Set(dt, c_center);
        const auto cn = hn::Set(dt, c_neighbor);
        for (std::size_t i = 1; i < s.extent(0) - 1; ++i)
        {
            std::size_t j = 1;
            for (; j + lanes <= s.extent(1) - 1; j += lanes)
            {
                const auto north_v = hn::LoadU(dt, &s(i - 1, j));
                const auto south_v = hn::LoadU(dt, &s(i + 1, j));
                const auto west_v = hn::LoadU(dt, &s(i, j - 1));
                const auto east_v = hn::LoadU(dt, &s(i, j + 1));
                const auto mid_v = hn::LoadU(dt, &s(i, j));
                const auto sum = hn::Add(hn::Add(north_v, south_v), hn::Add(west_v, east_v));
                hn::StoreU(hn::MulAdd(cc, mid_v, hn::Mul(cn, sum)), dt, &d(i, j));
            }
            for (; j < s.extent(1) - 1; ++j)
            {
                d(i, j) = c_center * s(i, j) + c_neighbor * ((s(i - 1, j) + s(i + 1, j)) + (s(i, j - 1) + s(i, j + 1)));
            }
        }
    }
}
HWY_AFTER_NAMESPACE();
