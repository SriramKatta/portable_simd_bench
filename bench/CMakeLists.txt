# One executable per kernel, bench_<kernel>, from bench/<kernel>.cpp. main.cpp is the same
# for all of them and compiled once.
add_library(bench_main OBJECT main.cpp)
target_link_libraries(bench_main PUBLIC benchmark::benchmark)
target_compile_options(bench_main PRIVATE ${PSB_WARNING_FLAGS})
target_compile_definitions(bench_main PRIVATE
    PSB_COMPILER_ID="${CMAKE_CXX_COMPILER_ID}"
    PSB_COMPILER_VERSION="${CMAKE_CXX_COMPILER_VERSION}"
    PSB_ARCH_FLAGS="${PSB_ARCH_FLAGS}")

foreach(kernel IN LISTS PSB_KERNELS)
    add_executable(bench_${kernel} ${kernel}.cpp)
    target_link_libraries(bench_${kernel} PRIVATE bench_main kernels)
    target_compile_options(bench_${kernel} PRIVATE ${PSB_WARNING_FLAGS})
endforeach()
