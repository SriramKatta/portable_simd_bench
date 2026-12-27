cmake_minimum_required(VERSION 3.25)
project(portable_simd_bench LANGUAGES CXX)

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type" FORCE)
endif()

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
# LTO would mix the per-backend flags and inline the kernels into the benchmark loop.
set(CMAKE_INTERPROCEDURAL_OPTIMIZATION OFF)

# ---- Options ----
# Read "Flag policy" in the README before changing PSB_ARCH_FLAGS.
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64|amd64)$")
    set(default_arch_flags "-march=native -mprefer-vector-width=512")
else()
    set(default_arch_flags "-mcpu=native")
endif()
set(PSB_ARCH_FLAGS "${default_arch_flags}" CACHE STRING "ISA flags applied to every backend")
separate_arguments(PSB_ARCH_FLAGS_LIST UNIX_COMMAND "${PSB_ARCH_FLAGS}")
set(PSB_WARNING_FLAGS -Wall -Wextra)
option(PSB_BUILD_TESTS "Build the correctness tests" ON)

if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(aarch64|arm64|AARCH64|ARM64)$")
    message(WARNING "This project has never been built for ARM. Run ctest and check the "
                    "generated code before trusting any result.")
endif()

# ---- Kernels ----
# Add a kernel here; its libraries, bench_<kernel> and test_<kernel> follow from the list.
set(PSB_STREAM_KERNELS copy scale add triad)  # in kernels/stream/<kernel>/
set(PSB_KERNELS ${PSB_STREAM_KERNELS} stencil5_raw stencil5_mdspan)
set(PSB_CORE_ONLY_KERNELS stencil5_mdspan)    # no ispc and pystencils version

# ---- Dependencies and helpers ----
include(cmake/CPM.cmake)
include(cmake/google_bench.cmake)
include(cmake/xsimd.cmake)
include(cmake/ghighway.cmake)
include(cmake/mdspan.cmake)
include(cmake/ispc.cmake)
include(cmake/pystencils.cmake)
include(cmake/export_asm.cmake)

add_subdirectory(kernels)
add_subdirectory(bench)
if(PSB_BUILD_TESTS)
    enable_testing()
    add_subdirectory(tests)
endif()
