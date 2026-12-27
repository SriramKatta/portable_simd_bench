# One static library per backend (kernels_<backend>), each with its own flags.

# ---- Flag vocabulary, per compiler -----------------------------------------
if(CMAKE_CXX_COMPILER_ID STREQUAL "GNU")
    # Disable the auto-vectorizer (loop and SLP) so only explicit SIMD remains.
    set(PSB_FLAGS_NO_AUTOVEC -fno-tree-vectorize)
    # Without this GCC replaces a copy loop by a call to memcpy, and we would
    # be benchmarking glibc, not the backend.
    set(PSB_FLAGS_NO_LIBCALL_IDIOMS -fno-tree-loop-distribute-patterns)
elseif(CMAKE_CXX_COMPILER_ID MATCHES "^(Clang|AppleClang)$")
    message(WARNING "The Clang flag set for the backends has not been verified "
                    "by disassembly yet; check the generated code before trusting results.")
    # Disable loop and SLP vectorizers.
    set(PSB_FLAGS_NO_AUTOVEC -fno-vectorize -fno-slp-vectorize)
    # Keep Clang from turning copy loops into libc calls.
    set(PSB_FLAGS_NO_LIBCALL_IDIOMS -fno-builtin-memcpy -fno-builtin-memmove -fno-builtin-memset)
else()
    message(FATAL_ERROR "Unsupported compiler '${CMAKE_CXX_COMPILER_ID}'. The per-backend flag "
                        "policy (disable auto-vectorization, avoid libc call idioms) is only "
                        "defined for GNU and Clang; add a branch in kernels/CMakeLists.txt.")
endif()

# ---- OpenMP simd support ---------------------------------------------------
include(CheckCXXCompilerFlag)
check_cxx_compiler_flag(-fopenmp-simd PSB_HAVE_OPENMP_SIMD)
if(NOT PSB_HAVE_OPENMP_SIMD)
    message(FATAL_ERROR "The compiler does not support -fopenmp-simd, required by the ompsimd backend.")
endif()

# ---- Kernels and backends --------------------------------------------------
# The kernels are listed once, in PSB_KERNELS in the top-level CMakeLists.txt.

add_library(kernels INTERFACE)

# psb_kernel_paths(<var>): <var> is a list of paths <kernel>/<file>. Replace the leading
# <kernel> by the kernel's directory, stream/<kernel> for those in PSB_STREAM_KERNELS.
function(psb_kernel_paths var)
    list(JOIN PSB_STREAM_KERNELS "|" stream)
    list(TRANSFORM ${var} REPLACE "^(${stream})/" "stream/\\1/")
    set(${var} ${${var}} PARENT_SCOPE)
endfunction()

# psb_add_backend(<backend> [AUTOVEC] [NO_ASM_EXPORT] [SOURCE_BACKEND <name>]
#                 [KERNELS ...] [COMPILE_OPTIONS ...] [LINK_LIBRARIES ...])
# The auto-vectorizer is off unless AUTOVEC is given, so that a new backend cannot
# pick up compiler-generated SIMD by forgetting a flag.
# SOURCE_BACKEND: compile kernels/<kernel>/<name>.cpp instead of <backend>.cpp, so two
# backends built with different flags can share one source (autovec uses reference.cpp).
# KERNELS: the kernels this backend implements (default: all of PSB_KERNELS).
# Every backend library gets the private definition PSB_BACKEND=<backend>, which a
# shared source uses to name its tag type (backends::PSB_BACKEND).
# NO_ASM_EXPORT: do not register the sources with psb_export_asm. For backends whose
# C++ source is only a forwarding wrapper (ispc, pystencils); their kernel code is
# exported separately below.
function(psb_add_backend backend)
    cmake_parse_arguments(ARG "AUTOVEC;NO_ASM_EXPORT" "SOURCE_BACKEND" "KERNELS;COMPILE_OPTIONS;LINK_LIBRARIES" ${ARGN})
    if(NOT ARG_KERNELS)
        set(ARG_KERNELS ${PSB_KERNELS})
    endif()
    # Convention: kernels/<kernel>/<backend>.cpp, unless SOURCE_BACKEND names another file.
    set(source_backend ${backend})
    if(ARG_SOURCE_BACKEND)
        set(source_backend ${ARG_SOURCE_BACKEND})
    endif()
    list(TRANSFORM ARG_KERNELS APPEND /${source_backend}.cpp OUTPUT_VARIABLE sources)
    psb_kernel_paths(sources)
    set(autovec_flags ${PSB_FLAGS_NO_AUTOVEC})
    if(ARG_AUTOVEC)
        set(autovec_flags "")
    endif()
    set(target kernels_${backend})
    add_library(${target} STATIC ${sources})
    target_include_directories(${target} PUBLIC ${PROJECT_SOURCE_DIR})
    target_compile_definitions(${target} PRIVATE PSB_BACKEND=${backend})
    target_compile_options(${target} PRIVATE
        ${PSB_WARNING_FLAGS}
        ${PSB_ARCH_FLAGS_LIST}
        ${PSB_FLAGS_NO_LIBCALL_IDIOMS}
        ${autovec_flags}
        ${ARG_COMPILE_OPTIONS})
    # Header-only; used by the *_mdspan kernels.
    target_link_libraries(${target} PRIVATE mdspan_headers ${ARG_LINK_LIBRARIES})
    if(NOT ARG_NO_ASM_EXPORT)
        if(ARG_SOURCE_BACKEND)
            psb_export_asm(${target} OUTPUT_NAME ${backend})
        else()
            psb_export_asm(${target})
        endif()
    endif()
    target_link_libraries(kernels INTERFACE ${target})
endfunction()

psb_add_backend(reference)
psb_add_backend(autovec         AUTOVEC SOURCE_BACKEND reference)
psb_add_backend(ompsimd         COMPILE_OPTIONS -fopenmp-simd)
psb_add_backend(simd_intrinsics)
psb_add_backend(xsimd           LINK_LIBRARIES xsimd)
psb_add_backend(highway         LINK_LIBRARIES hwy)

# The kernels of the optional backends below: all but PSB_CORE_ONLY_KERNELS.
set(PSB_OPTIONAL_BACKEND_KERNELS ${PSB_KERNELS})
list(REMOVE_ITEM PSB_OPTIONAL_BACKEND_KERNELS ${PSB_CORE_ONLY_KERNELS})

# ---- ISPC backend (optional) -----------------------------------------------
# Only when cmake/ispc.cmake found an ISPC compiler. The C++ wrapper
# (<kernel>/ispc.cpp) goes through psb_add_backend like every other backend; the
# .ispc sources are compiled by psb_target_ispc_sources (see cmake/ispc.cmake) into
# kernels_ispc, without any of the GCC flags.
if(PSB_HAVE_ISPC)
    message(WARNING "The ispc backend was written without an ISPC compiler available and has "
                    "never been built or run. Check the kernels/<kernel>/<kernel>.ispc files, the generated headers "
                    "and the compile command before trusting it or its results.")

    psb_add_backend(ispc NO_ASM_EXPORT KERNELS ${PSB_OPTIONAL_BACKEND_KERNELS})

    # Convention: kernels/<kernel>/<kernel>.ispc.
    list(TRANSFORM PSB_OPTIONAL_BACKEND_KERNELS REPLACE "(.+)" "\\1/\\1.ispc" OUTPUT_VARIABLE PSB_ISPC_SOURCES)
    psb_kernel_paths(PSB_ISPC_SOURCES)
    psb_target_ispc_sources(kernels_ispc SOURCES ${PSB_ISPC_SOURCES})
    # The .ispc sources are compiled in kernels_ispc_ispc_objects: <kernel>/<kernel>.ispc
    # is exported to <kernel>/ispc.s.
    psb_export_asm(kernels_ispc_ispc_objects OUTPUT_NAME ispc)
    target_compile_definitions(kernels INTERFACE PSB_HAVE_ISPC)
endif()

# ---- pystencils backend (optional) -----------------------------------------
# Only when cmake/pystencils.cmake found pystencils and pystencils-sfg. The C++ wrapper
# (<kernel>/pystencils.cpp) goes through psb_add_backend like every other backend; the
# generator scripts are run and their output compiled into kernels_pystencils by
# psb_target_pystencils_sources (see cmake/pystencils.cmake).
if(PSB_HAVE_PYSTENCILS)
    message(WARNING "The pystencils backend was written without pystencils available and has "
                    "never been generated or built. Check the kernels/<kernel>/<kernel>_pystencils.py scripts, the "
                    "generated headers and the compile command before trusting it or its results.")

    psb_add_backend(pystencils NO_ASM_EXPORT KERNELS ${PSB_OPTIONAL_BACKEND_KERNELS})

    # Convention: kernels/<kernel>/<kernel>_pystencils.py.
    list(TRANSFORM PSB_OPTIONAL_BACKEND_KERNELS REPLACE "(.+)" "\\1/\\1_pystencils.py" OUTPUT_VARIABLE PSB_PYSTENCILS_SCRIPTS)
    psb_kernel_paths(PSB_PYSTENCILS_SCRIPTS)
    # pystencils_common.py is imported by every script, so editing it regenerates them.
    psb_target_pystencils_sources(kernels_pystencils SCRIPTS ${PSB_PYSTENCILS_SCRIPTS}
                                  DEPENDS pystencils_common.py)
    # The generated <kernel>_pystencils.cpp holds the kernel: export it to <kernel>/pystencils.s.
    get_target_property(psb_pystencils_generated kernels_pystencils SOURCES)
    list(FILTER psb_pystencils_generated INCLUDE REGEX "/[^/]+_pystencils\\.cpp$")
    set(psb_pystencils_asm "")
    foreach(src IN LISTS psb_pystencils_generated)
        cmake_path(GET src STEM stem)
        string(REGEX REPLACE "_pystencils$" "" kernel "${stem}")
        list(APPEND psb_pystencils_asm "${kernel}/pystencils.s")
    endforeach()
    psb_kernel_paths(psb_pystencils_asm)
    psb_export_asm(kernels_pystencils SOURCES ${psb_pystencils_generated} OUTPUTS ${psb_pystencils_asm})
    target_compile_definitions(kernels INTERFACE PSB_HAVE_PYSTENCILS)
endif()

