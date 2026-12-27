# Optional pystencils backend: sets PSB_HAVE_PYSTENCILS and defines
# psb_target_pystencils_sources(). Python packages are never installed; point CMake at an
# environment with -DPystencilsSfg_PYTHON_INTERPRETER=/path/to/venv/bin/python.

option(PSB_ENABLE_PYSTENCILS "Build the pystencils backend if pystencils and pystencils-sfg are available" ON)
set(PSB_PYSTENCILS_TARGET "CurrentCPU" CACHE STRING
    "pystencils SIMD target for the pystencils backend; must match PSB_ARCH_FLAGS")
set_property(CACHE PSB_PYSTENCILS_TARGET PROPERTY STRINGS
    CurrentCPU X86_SSE X86_AVX X86_AVX512 ARM_NEON)

set(PSB_HAVE_PYSTENCILS OFF)
if(PSB_ENABLE_PYSTENCILS)
    # Same precedence as pystencils-sfg's own find module.
    set(psb_python python3)
    if(DEFINED CACHE{PystencilsSfg_PYTHON_INTERPRETER})
        set(psb_python "${PystencilsSfg_PYTHON_INTERPRETER}")
    elseif(DEFINED PystencilsSfg_PYTHON_PATH)
        set(psb_python "${PystencilsSfg_PYTHON_PATH}")
    else()
        find_package(Python COMPONENTS Interpreter QUIET)
        if(Python_Interpreter_FOUND)
            set(psb_python "${Python_EXECUTABLE}")
        endif()
    endif()

    execute_process(COMMAND "${psb_python}" -c "import pystencils, pystencilssfg"
                    RESULT_VARIABLE rc OUTPUT_QUIET ERROR_QUIET)
    if(rc EQUAL 0)
        # pystencils-sfg writes its find module itself, so it matches the installed version.
        set(psb_find_dir "${CMAKE_BINARY_DIR}/pystencilssfg_cmake")
        file(MAKE_DIRECTORY "${psb_find_dir}")
        execute_process(COMMAND "${psb_python}" -m pystencilssfg cmake make-find-module
                        WORKING_DIRECTORY "${psb_find_dir}"
                        RESULT_VARIABLE rc OUTPUT_QUIET ERROR_QUIET)
    endif()
    if(rc EQUAL 0)
        list(APPEND CMAKE_MODULE_PATH "${psb_find_dir}")
        set(PystencilsSfg_PYTHON_PATH "${psb_python}")
        find_package(PystencilsSfg QUIET)
        if(PystencilsSfg_FOUND)
            set(PSB_HAVE_PYSTENCILS ON)
        endif()
    endif()

    if(NOT PSB_HAVE_PYSTENCILS)
        message(STATUS "pystencils and pystencils-sfg are not usable (Python: ${psb_python}): "
                       "the pystencils backend is skipped (point CMake at a Python that has both "
                       "packages with -DPystencilsSfg_PYTHON_INTERPRETER=/path/to/venv/bin/python)")
    endif()
endif()

# psb_target_pystencils_sources(<target> SCRIPTS <x.py>... [DEPENDS <file>...])
# Run the generator scripts and compile their output into <target>. The generated headers
# are included as "gen/<script stem>.hpp". DEPENDS: files the scripts import.
function(psb_target_pystencils_sources target)
    cmake_parse_arguments(ARG "" "" "SCRIPTS;DEPENDS" ${ARGN})
    list(TRANSFORM ARG_SCRIPTS PREPEND "${CMAKE_CURRENT_SOURCE_DIR}/")
    list(TRANSFORM ARG_DEPENDS PREPEND "${CMAKE_CURRENT_SOURCE_DIR}/")

    # Rewritten only when the SIMD target changes, which then regenerates the code.
    set(stamp ${CMAKE_CURRENT_BINARY_DIR}/${target}_pystencils_target.txt)
    file(CONFIGURE OUTPUT ${stamp} CONTENT "${PSB_PYSTENCILS_TARGET}\n")

    pystencilssfg_generate_target_sources(${target}
        SCRIPTS ${ARG_SCRIPTS}
        SCRIPT_ARGS --target=${PSB_PYSTENCILS_TARGET}
        DEPENDS ${stamp} ${ARG_DEPENDS})
endfunction()
