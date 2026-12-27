#pragma once

#include <cstddef>

#include "kernels/common.hpp"

// Five-point stencil over a row-major rows x cols grid of double:
//
//     dst(i, j) = c_center * src(i, j)
//               + c_neighbor * ((src(i - 1, j) + src(i + 1, j)) + (src(i, j - 1) + src(i, j + 1)))
//
// for every interior point, 1 <= i < rows - 1 and 1 <= j < cols - 1, where (i, j) is the
// element at offset i * cols + j.
//
// Contract for every overload: the boundary of dst (first and last row and column) and
// everything outside the rows * cols elements is neither read nor written; a grid with fewer
// than 3 rows or columns has no interior and nothing is written. dst and src must not
// overlap. There is no alignment requirement. The multiply-adds may be contracted into fused
// multiply-adds.
//
// Indexing style: Kokkos::mdspan (kernels/mdspan.hpp). src and dst are wrapped in row-major
// 2-D mdspans and every element is addressed as g(i, j); the SIMD backends load from
// &g(i, j). kernels/stencil5_raw/ is the same kernel with raw pointer arithmetic. Only the
// core (C++) backends implement this one: ispc and pystencils generate their own indexing
// code (PSB_CORE_ONLY_KERNELS in CMakeLists.txt).
//
// One translation unit per backend (kernels/stencil5_mdspan/<backend>.cpp), compiled with that
// backend's flags; see kernels/stream/triad/triad.hpp for the conventions.
#define PSB_DECLARE_STENCIL5_MDSPAN(backend)                                                          \
    void stencil5_mdspan(backends::backend, double *RESTRICT_KW dst, const double *RESTRICT_KW src, \
                         std::size_t rows, std::size_t cols, double c_center, double c_neighbor);

namespace kernels
{
    PSB_FOR_EACH_CORE_BACKEND(PSB_DECLARE_STENCIL5_MDSPAN)
}

#undef PSB_DECLARE_STENCIL5_MDSPAN
