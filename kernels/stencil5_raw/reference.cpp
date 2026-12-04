#include "kernels/stencil5_raw/stencil5_raw.hpp"

#ifndef PSB_BACKEND
#error "PSB_BACKEND is not defined; build through CMake (psb_add_backend sets it)."
#endif

namespace kernels
{
    // This plain loop is compiled twice: as `reference` (vectorizer off) and as
    // `autovec` (vectorizer on). CMake sets PSB_BACKEND to the backend being built.
    void stencil5_raw(backends::PSB_BACKEND, double *RESTRICT_KW dst, const double *RESTRICT_KW src, std::size_t rows, std::size_t cols, double c_center, double c_neighbor)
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
            for (std::size_t j = 1; j < cols - 1; ++j)
            {
                out[j] = c_center * center[j] + c_neighbor * ((north[j] + south[j]) + (center[j - 1] + center[j + 1]));
            }
        }
    }
}
