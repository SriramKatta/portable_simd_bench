#include "kernels/stencil5_mdspan/stencil5_mdspan.hpp"
#include "kernels/mdspan.hpp"

#ifndef PSB_BACKEND
#error "PSB_BACKEND is not defined; build through CMake (psb_add_backend sets it)."
#endif

namespace kernels
{
    // This plain loop is compiled twice: as `reference` (vectorizer off) and as
    // `autovec` (vectorizer on). CMake sets PSB_BACKEND to the backend being built.
    void stencil5_mdspan(backends::PSB_BACKEND, double *RESTRICT_KW dst, const double *RESTRICT_KW src, std::size_t rows, std::size_t cols, double c_center, double c_neighbor)
    {
        const const_grid2d s(src, rows, cols);
        const grid2d d(dst, rows, cols);
        if (s.extent(0) < 3 || s.extent(1) < 3)
        {
            return;
        }
        for (std::size_t i = 1; i < s.extent(0) - 1; ++i)
        {
            for (std::size_t j = 1; j < s.extent(1) - 1; ++j)
            {
                d(i, j) = c_center * s(i, j) + c_neighbor * ((s(i - 1, j) + s(i + 1, j)) + (s(i, j - 1) + s(i, j + 1)));
            }
        }
    }
}
