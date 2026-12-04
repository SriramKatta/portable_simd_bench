#include <benchmark/benchmark.h>

#include <cstddef>

#include "bench/stencil5.hpp"
#include "kernels/stencil5_mdspan/stencil5_mdspan.hpp"

namespace
{
    template <typename Backend>
    void bm_stencil5_mdspan(benchmark::State &state)
    {
        stencil5_bench::run(state, [](double *dst, const double *src, std::size_t rows, std::size_t cols,
                                      double c_center, double c_neighbor)
                            { kernels::stencil5_mdspan(Backend{}, dst, src, rows, cols, c_center, c_neighbor); });
    }
}

#define PSB_REGISTER_STENCIL5_MDSPAN(name)                                                                \
    [[maybe_unused]] static benchmark::Benchmark *const registered_##name =                              \
        benchmark::RegisterBenchmark("stencil5_mdspan/" #name, bm_stencil5_mdspan<backends::name>) \
            ->Apply(stencil5_bench::sizes);

PSB_FOR_EACH_CORE_BACKEND(PSB_REGISTER_STENCIL5_MDSPAN)
