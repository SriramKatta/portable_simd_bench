# Optional ISPC backend: sets PSB_HAVE_ISPC and defines psb_target_ispc_sources().
# ISPC is never downloaded; point CMake at it with -DCMAKE_ISPC_COMPILER=/path/to/ispc.

option(PSB_ENABLE_ISPC "Build the ISPC backend if an ISPC compiler is found" ON)
set(PSB_ISPC_TARGET "host" CACHE STRING "Single ISPC --target, e.g. avx512icl-x8 or avx2-i64x4")

set(PSB_HAVE_ISPC OFF)
if(PSB_ENABLE_ISPC)
    include(CheckLanguage)
    check_language(ISPC)
    if(CMAKE_ISPC_COMPILER)
        if(PSB_ISPC_TARGET MATCHES ",")
            message(FATAL_ERROR "PSB_ISPC_TARGET must be a single ISPC target, got '${PSB_ISPC_TARGET}'.")
        endif()
        enable_language(ISPC)
        set(PSB_HAVE_ISPC ON)
    else()
        message(STATUS "No ISPC compiler found: the ispc backend is skipped "
                       "(point CMake at one with -DCMAKE_ISPC_COMPILER=/path/to/ispc)")
    endif()
endif()

# psb_target_ispc_sources(<target> <a.ispc>...)
# Compile the sources in the library <target>_ispc_objects, which keeps the C++ flags of
# <target> away from ISPC, and add the objects to <target>. The generated headers are
# included as "<source stem>_ispc.h".
function(psb_target_ispc_sources target)
    set(objects ${target}_ispc_objects)
    # CMake resolves ISPC_HEADER_DIRECTORY against the top-level binary directory (not the
    # current one, as documented), and the Makefile generators do not create it.
    set(header_dir ispc_headers/${target})
    file(MAKE_DIRECTORY ${CMAKE_BINARY_DIR}/${header_dir})

    add_library(${objects} OBJECT ${ARGN})
    set_target_properties(${objects} PROPERTIES ISPC_HEADER_DIRECTORY ${header_dir})
    # 64-bit addressing because the kernel sizes are std::size_t; ISPC defaults to 32.
    target_compile_options(${objects} PRIVATE --target=${PSB_ISPC_TARGET} --addressing=64)

    target_sources(${target} PRIVATE $<TARGET_OBJECTS:${objects}>)
    target_include_directories(${target} PRIVATE ${CMAKE_BINARY_DIR}/${header_dir})
    add_dependencies(${target} ${objects})  # the headers must exist first
endfunction()
