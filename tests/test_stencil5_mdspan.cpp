#include "kernels/stencil5_mdspan/stencil5_mdspan.hpp"
#include "tests/stencil5_test.hpp"

namespace
{
    template <typename Backend>
    bool check_backend(const char *name)
    {
        return stencil5_test::check("stencil5_mdspan", name,
                                    [](double *dst, const double *src, std::size_t rows, std::size_t cols,
                                       double c_center, double c_neighbor)
                                    { kernels::stencil5_mdspan(Backend{}, dst, src, rows, cols, c_center, c_neighbor); });
    }
}

#define PSB_CHECK_STENCIL5_MDSPAN(name) ok = check_backend<backends::name>(#name) && ok;

int main()
{
    bool ok = true;
    // Core backends only: ispc and pystencils do not implement this kernel.
    PSB_FOR_EACH_CORE_BACKEND(PSB_CHECK_STENCIL5_MDSPAN)
    return ok ? 0 : 1;
}
