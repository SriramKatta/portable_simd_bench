#pragma once

#include <benchmark/benchmark.h>

#include <cstddef>
#include <cstdint>

#include "bench/stream.hpp"

// What the five-point stencil benchmarks (bench/stencil5_<style>.cpp) have in common.
namespace stencil5_bench
{
    // Coefficients of a Jacobi-like smoother; any finite values would do.
    constexpr double kCenter = 0.5;
    constexpr double kNeighbor = 0.125;

    // Runs call(dst, src, rows, cols, c_center, c_neighbor) on a square grid of
    // state.range(0) rows and columns. The arrays are page-aligned and touched once, as for
    // the STREAM kernels (bench/stream.hpp).
    template <typename Call>
    void run(benchmark::State &state, Call call)
    {
        const std::size_t rows = static_cast<std::size_t>(state.range(0));
        const std::size_t cols = rows;
        stream_bench::stream_array src(rows * cols, stream_bench::source_value);
        stream_bench::stream_array dst(rows * cols, stream_bench::zero_value);

        for (auto _ : state)
        {
            // Out-of-line call into the backend TU; nothing else is needed here.
            call(dst.data(), src.data(), rows, cols, kCenter, kNeighbor);
        }

        // Items are interior points. Bytes follow the STREAM convention: the grid is read
        // once and written once; neighbour reuse through the cache is not counted.
        const std::int64_t iterations = static_cast<std::int64_t>(state.iterations());
        state.SetItemsProcessed(iterations * static_cast<std::int64_t>((rows - 2) * (cols - 2)));
        state.SetBytesProcessed(iterations * static_cast<std::int64_t>(rows * cols) * 2 *
                                static_cast<std::int64_t>(sizeof(double)));
    }

    // Square grids from 64 x 64 (32 KiB per array) to 4096 x 4096 (128 MiB per array).
    inline void sizes(benchmark::Benchmark *b)
    {
        b->RangeMultiplier(2)->Range(64, 4096);
    }
}
