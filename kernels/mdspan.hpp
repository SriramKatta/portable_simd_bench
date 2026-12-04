#pragma once

#include <cstddef>

// The one place that includes the kokkos/mdspan single header (cmake/mdspan.cmake), so that
// every translation unit configures it the same way:
//  * the header puts mdspan into namespace std unless told otherwise; keep it in Kokkos;
//  * the project is C++20, which has no multi-argument operator[], so mdspan offers
//    operator() instead when MDSPAN_USE_PAREN_OPERATOR is 1: element (i, j) is g(i, j).
#define MDSPAN_IMPL_STANDARD_NAMESPACE Kokkos
#define MDSPAN_USE_PAREN_OPERATOR 1
#include <mdspan.hpp>

namespace kernels
{
    // Row-major 2-D views of double with run-time extents (layout_right: element (i, j) is at
    // offset i * extent(1) + j).
    using grid2d = Kokkos::mdspan<double, Kokkos::dextents<std::size_t, 2>>;
    using const_grid2d = Kokkos::mdspan<const double, Kokkos::dextents<std::size_t, 2>>;
}
