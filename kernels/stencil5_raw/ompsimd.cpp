#include <cstddef>

#include "kernels/stencil5_raw/stencil5_raw.hpp"

namespace kernels
{
    // The inner loop runs over one row; #pragma omp simd vectorizes it. Its index is signed:
    // GCC 14 with -fno-tree-vectorize (the ompsimd flags) does not vectorize this loop under
    // omp simd with an unsigned std::size_t index ("reduction used in loop"), but does with
    // std::ptrdiff_t.
    void stencil5_raw(backends::ompsimd, double *RESTRICT_KW dst, const double *RESTRICT_KW src, std::size_t rows, std::size_t cols, double c_center, double c_neighbor)
    {
        if (rows < 3 || cols < 3)
        {
            return;
        }
        for (std::size_t i = 1; i < rows - 1; ++i)
        {
            const double *north = src + (i - 1) * cols;
            const double *center = src + i * cols;
            const double *south = src + (i + 1) * cols;
            double *out = dst + i * cols;
#pragma omp simd
            for (std::ptrdiff_t j = 1; j < static_cast<std::ptrdiff_t>(cols) - 1; ++j)
            {
                out[j] = c_center * center[j] + c_neighbor * ((north[j] + south[j]) + (center[j - 1] + center[j + 1]));
            }
        }
    }
}
