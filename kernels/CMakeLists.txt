# One static library per backend, kernels_<backend>, each with its own flags.
# Linking `kernels` links all of them.
add_library(kernels INTERFACE)

# NO_AUTOVEC:  only explicit SIMD remains.
# NO_LIBCALLS: copy loops are not replaced by memcpy.
if(CMAKE_CXX_COMPILER_ID STREQUAL "GNU")
    set(PSB_NO_AUTOVEC -fno-tree-vectorize)
    set(PSB_NO_LIBCALLS -fno-tree-loop-distribute-patterns)
elseif(CMAKE_CXX_COMPILER_ID MATCHES "^(Clang|AppleClang)$")
    message(WARNING "The Clang flags have not been verified by disassembly; "
                    "check the generated code before trusting results.")
    set(PSB_NO_AUTOVEC -fno-vectorize -fno-slp-vectorize)
    set(PSB_NO_LIBCALLS -fno-builtin-memcpy -fno-builtin-memmove -fno-builtin-memset)
else()
    message(FATAL_ERROR "No backend flags defined for compiler '${CMAKE_CXX_COMPILER_ID}'.")
endif()

# psb_kernel_files(<var> <file> <kernel>...)
# Set <var> to the path of <file> for each kernel; "<kernel>" in <file> is the kernel's name.
function(psb_kernel_files var file)
    set(paths "")
    foreach(kernel IN LISTS ARGN)
        string(REPLACE "<kernel>" "${kernel}" name "${file}")
        if(kernel IN_LIST PSB_STREAM_KERNELS)
            list(APPEND paths stream/${kernel}/${name})
        else()
            list(APPEND paths ${kernel}/${name})
        endif()
    endforeach()
    set(${var} ${paths} PARENT_SCOPE)
endfunction()

# psb_add_backend(<backend> [options])
#   AUTOVEC                 leave the auto-vectorizer on
#   NO_ASM_EXPORT           the sources only forward to code that is exported separately
#   SOURCE_BACKEND <name>   compile <name>.cpp instead of <backend>.cpp
#   KERNELS <kernel>...     default: PSB_KERNELS
#   COMPILE_OPTIONS, LINK_LIBRARIES
function(psb_add_backend backend)
    cmake_parse_arguments(ARG "AUTOVEC;NO_ASM_EXPORT" "SOURCE_BACKEND"
                          "KERNELS;COMPILE_OPTIONS;LINK_LIBRARIES" ${ARGN})
    if(NOT ARG_KERNELS)
        set(ARG_KERNELS ${PSB_KERNELS})
    endif()
    if(NOT ARG_SOURCE_BACKEND)
        set(ARG_SOURCE_BACKEND ${backend})
    endif()
    if(ARG_AUTOVEC)
        set(PSB_NO_AUTOVEC "")
    endif()

    set(target kernels_${backend})
    psb_kernel_files(sources ${ARG_SOURCE_BACKEND}.cpp ${ARG_KERNELS})
    add_library(${target} STATIC ${sources})
    target_include_directories(${target} PUBLIC ${PROJECT_SOURCE_DIR})
    # Lets a shared source name its tag type, backends::PSB_BACKEND.
    target_compile_definitions(${target} PRIVATE PSB_BACKEND=${backend})
    target_compile_options(${target} PRIVATE
        ${PSB_WARNING_FLAGS} ${PSB_ARCH_FLAGS_LIST}
        ${PSB_NO_LIBCALLS} ${PSB_NO_AUTOVEC} ${ARG_COMPILE_OPTIONS})
    target_link_libraries(${target} PRIVATE mdspan_headers ${ARG_LINK_LIBRARIES})
    target_link_libraries(kernels INTERFACE ${target})
    if(NOT ARG_NO_ASM_EXPORT)
        psb_export_asm(${target} OUTPUT_NAME ${backend})
    endif()
endfunction()

# ---- Core backends ----
psb_add_backend(reference)
psb_add_backend(autovec         AUTOVEC SOURCE_BACKEND reference)
psb_add_backend(ompsimd         COMPILE_OPTIONS -fopenmp-simd)
psb_add_backend(simd_intrinsics)
psb_add_backend(xsimd           LINK_LIBRARIES xsimd)
psb_add_backend(highway         LINK_LIBRARIES hwy)

# ---- Optional backends ----
set(optional_kernels ${PSB_KERNELS})
list(REMOVE_ITEM optional_kernels ${PSB_CORE_ONLY_KERNELS})

if(PSB_HAVE_ISPC)
    message(WARNING "The ispc backend has never been built or run; check it before trusting its results.")
    psb_add_backend(ispc NO_ASM_EXPORT KERNELS ${optional_kernels})
    psb_kernel_files(ispc_sources "<kernel>.ispc" ${optional_kernels})
    psb_target_ispc_sources(kernels_ispc ${ispc_sources})
    psb_export_asm(kernels_ispc_ispc_objects OUTPUT_NAME ispc)
    target_compile_definitions(kernels INTERFACE PSB_HAVE_ISPC)
endif()

if(PSB_HAVE_PYSTENCILS)
    message(WARNING "The pystencils backend has never been built or run; check it before trusting its results.")
    psb_add_backend(pystencils NO_ASM_EXPORT KERNELS ${optional_kernels})
    psb_kernel_files(scripts "<kernel>_pystencils.py" ${optional_kernels})
    psb_target_pystencils_sources(kernels_pystencils SCRIPTS ${scripts} DEPENDS pystencils_common.py)

    # Export the generated <kernel>_pystencils.cpp as <kernel>/pystencils.s.
    get_target_property(sources kernels_pystencils SOURCES)
    set(generated "")
    foreach(kernel IN LISTS optional_kernels)
        set(source ${sources})
        list(FILTER source INCLUDE REGEX "/${kernel}_pystencils\\.cpp$")
        list(APPEND generated ${source})
    endforeach()
    psb_kernel_files(asm_files pystencils.s ${optional_kernels})
    psb_export_asm(kernels_pystencils SOURCES ${generated} OUTPUTS ${asm_files})
    target_compile_definitions(kernels INTERFACE PSB_HAVE_PYSTENCILS)
endif()
