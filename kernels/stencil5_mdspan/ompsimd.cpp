#include <cstddef>

#include "kernels/stencil5_mdspan/stencil5_mdspan.hpp"
#include "kernels/mdspan.hpp"

namespace kernels
{
    // The inner loop runs over one row, under #pragma omp simd. Its index is signed, as in
    // kernels/stencil5_raw/ompsimd.cpp, where that is what lets GCC 14 vectorize it with
    // -fno-tree-vectorize (the ompsimd flags). Here it does not help with GCC 14: mdspan
    // converts every index to its unsigned index_type, and GCC reports "reduction used in
    // loop" and leaves the loop scalar (also with a signed index_type). Clang vectorizes it.
    void stencil5_mdspan(backends::ompsimd, double *RESTRICT_KW dst, const double *RESTRICT_KW src, std::size_t rows, std::size_t cols, double c_center, double c_neighbor)
    {
        const const_grid2d s(src, rows, cols);
        const grid2d d(dst, rows, cols);
        if (s.extent(0) < 3 || s.extent(1) < 3)
        {
            return;
        }
        for (std::size_t i = 1; i < s.extent(0) - 1; ++i)
        {
#pragma omp simd
            for (std::ptrdiff_t j = 1; j < static_cast<std::ptrdiff_t>(s.extent(1)) - 1; ++j)
            {
                d(i, j) = c_center * s(i, j) + c_neighbor * ((s(i - 1, j) + s(i + 1, j)) + (s(i, j - 1) + s(i, j + 1)));
            }
        }
    }
}
