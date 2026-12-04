#pragma once

#include <cstddef>
#include <cstdio>
#include <vector>

// What the five-point stencil tests (tests/test_stencil5_<style>.cpp) have in common: the
// contract checks of kernels/stencil5_<style>/stencil5_<style>.hpp for one backend.
namespace stencil5_test
{
    constexpr std::size_t kGuard = 8;
    constexpr double kSentinel = -12345.5;
    // Exact in binary, and the sources are small integers, so every result is exact and
    // independent of evaluation order and of FMA contraction.
    constexpr double kCenter = 2.0;
    constexpr double kNeighbor = 0.5;

    inline double source_value(std::size_t k)
    {
        return 1.0 + static_cast<double>((k * 7) % 61);
    }

    // One rows x cols grid with dst and src each at offset 0 and 1 from the start of their
    // allocation, and guard zones around dst. call(dst, src, rows, cols, c_center, c_neighbor)
    // runs the kernel.
    template <typename Call>
    bool check_grid(const char *kernel, const char *name, Call call, std::size_t rows, std::size_t cols)
    {
        const std::size_t n = rows * cols;
        for (std::size_t offsets = 0; offsets < 4; ++offsets)
        {
            const std::size_t dst_offset = offsets & 1;
            const std::size_t src_offset = (offsets >> 1) & 1;

            std::vector<double> dst_storage(dst_offset + kGuard + n + kGuard, kSentinel);
            double *dst = dst_storage.data() + dst_offset + kGuard;
            std::vector<double> src_storage(src_offset + n);
            for (std::size_t k = 0; k < src_storage.size(); ++k)
            {
                src_storage[k] = source_value(k);
            }
            const std::vector<double> src_expected = src_storage;
            const double *src = src_storage.data() + src_offset;

            call(dst, src, rows, cols, kCenter, kNeighbor);

            auto at = [&](std::size_t i, std::size_t j) { return src[i * cols + j]; };
            for (std::size_t i = 0; i < rows; ++i)
            {
                for (std::size_t j = 0; j < cols; ++j)
                {
                    const bool interior = i >= 1 && i + 1 < rows && j >= 1 && j + 1 < cols;
                    const double expected =
                        interior ? kCenter * at(i, j) +
                                       kNeighbor * ((at(i - 1, j) + at(i + 1, j)) + (at(i, j - 1) + at(i, j + 1)))
                                 : kSentinel;
                    if (dst[i * cols + j] != expected)
                    {
                        std::printf("FAIL %s/%s: %zux%zu offsets=%zu (%zu,%zu): %s\n", kernel, name, rows,
                                    cols, offsets, i, j, interior ? "interior mismatch" : "boundary written");
                        return false;
                    }
                }
            }
            for (std::size_t g = 0; g < dst_offset + kGuard; ++g)
            {
                if (dst_storage[g] != kSentinel)
                {
                    std::printf("FAIL %s/%s: %zux%zu offsets=%zu: guard before dst overwritten\n", kernel,
                                name, rows, cols, offsets);
                    return false;
                }
            }
            for (std::size_t g = 0; g < kGuard; ++g)
            {
                if (dst[n + g] != kSentinel)
                {
                    std::printf("FAIL %s/%s: %zux%zu offsets=%zu: guard after dst overwritten\n", kernel,
                                name, rows, cols, offsets);
                    return false;
                }
            }
            if (src_storage != src_expected)
            {
                std::printf("FAIL %s/%s: %zux%zu offsets=%zu: source modified\n", kernel, name, rows, cols,
                            offsets);
                return false;
            }
        }
        return true;
    }

    // Every grid from 0 x 0 to 37 x 37 (covers rows and columns shorter than, equal to and
    // longer than one or several vectors), plus sizes 130 and 259 in each dimension.
    template <typename Call>
    bool check(const char *kernel, const char *name, Call call)
    {
        std::vector<std::size_t> sizes;
        for (std::size_t s = 0; s <= 37; ++s)
        {
            sizes.push_back(s);
        }
        sizes.push_back(130);
        sizes.push_back(259);
        for (std::size_t rows : sizes)
        {
            for (std::size_t cols : sizes)
            {
                if (!check_grid(kernel, name, call, rows, cols))
                {
                    return false;
                }
            }
        }
        std::printf("PASS %s/%s\n", kernel, name);
        return true;
    }
}
