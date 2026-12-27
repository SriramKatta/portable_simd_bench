# Export the compiler-emitted assembly (-S) of every registered target.
#
#   psb_export_asm(<target> [OUTPUT_NAME <stem>] [SOURCES <src>... OUTPUTS <rel.s>...])
#
# For each C/C++ or ISPC source of <target> this writes
#   ${PSB_ASM_DIR}/<source path relative to the target's source dir, .s>
# e.g. build/asm/stream/copy/xsimd.s, ready for OSACA / llvm-mca or for diffing backends.
# OUTPUT_NAME replaces the file stem of every output (directory kept): with
# OUTPUT_NAME autovec, stream/copy/reference.cpp is written to stream/copy/autovec.s. Needed when
# two targets compile the same source (see SOURCE_BACKEND in psb_add_backend).
# SOURCES/OUTPUTS export only the listed sources of <target>, the i-th source to the
# i-th path under PSB_ASM_DIR. Use it for generated sources, whose path relative to the
# source dir means nothing (see the pystencils backend in kernels/CMakeLists.txt).
#
# Central switches:
#   target asm         builds every export: cmake --build build --target asm
#   PSB_EXPORT_ASM     (OFF) when ON, `asm` is part of the default build
#   PSB_ASM_DIR        output directory (default <build>/asm)
#   PSB_ASM_FLAGS      extra flags for the export ONLY (e.g. "-fverbose-asm -masm=intel")
#   PSB_ASM_DEMANGLE   (ON) pipe every .s through c++filt (PSB_CXXFILT) so symbols read
#                      as C++ names. The result is for reading and diffing; tools that
#                      re-assemble it (llvm-mca, as) need it OFF, since demangled names
#                      contain spaces and parentheses.
#
# Why a mirror instead of a hand-written command line: the exported assembly
# must be what the benchmark runs. For each source we create an EXCLUDE_FROM_ALL
# OBJECT library that reads the original target's compile options, definitions,
# include directories, C++ standard settings and linked libraries (for their
# usage requirements, e.g. xsimd/hwy -isystem paths), so CMake itself generates
# the compile command. It differs only by -S (GCC/Clang then write assembly text
# to the "object" file, even though CMake also passes -c). A custom command copies
# that file to its final .s path. One helper per source keeps the mapping 1:1.
#
# ISPC sources cannot use the mirror: CMake's ISPC rule passes --emit-obj after the
# target's flags, and the last --emit-* wins. They get a custom command instead, running
# the ISPC compiler with the target's compile options, definitions and include
# directories, CMAKE_ISPC_FLAGS(_<CONFIG>) and --emit-asm.
#
# Notes: compile options/definitions/includes are mirrored lazily (generator
# expressions); linked libraries and the property list below are read when
# psb_export_asm() is called, so call it after the target is fully set up.
# Per-source COMPILE_OPTIONS/COMPILE_DEFINITIONS are not mirrored.

option(PSB_EXPORT_ASM "Build the assembly export as part of the default build" OFF)
set(PSB_ASM_DIR "${CMAKE_BINARY_DIR}/asm" CACHE PATH "Directory receiving the exported assembly")
set(PSB_ASM_FLAGS "" CACHE STRING "Extra flags for the assembly export only (space-separated)")
separate_arguments(PSB_ASM_FLAGS_LIST UNIX_COMMAND "${PSB_ASM_FLAGS}")
option(PSB_ASM_DEMANGLE "Demangle C++ symbols in the exported assembly (c++filt)" ON)
if(PSB_ASM_DEMANGLE)
    find_program(PSB_CXXFILT NAMES c++filt llvm-cxxfilt DOC "C++ demangler for the assembly export")
    if(NOT PSB_CXXFILT)
        message(WARNING "PSB_ASM_DEMANGLE is ON but no c++filt/llvm-cxxfilt was found; "
                        "the exported assembly keeps mangled names.")
    endif()
endif()

# The command that turns the raw compiler output <in> into the final <out>: a demangling
# filter, or a plain copy. Sets <var> to the COMMAND arguments.
function(_psb_asm_finalize_command var in out)
    if(PSB_ASM_DEMANGLE AND PSB_CXXFILT)
        set(${var} ${CMAKE_COMMAND} -DCXXFILT=${PSB_CXXFILT} "-DASM_IN=${in}" "-DASM_OUT=${out}"
                   -P "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/demangle_asm.cmake" PARENT_SCOPE)
    else()
        set(${var} ${CMAKE_COMMAND} -E copy "${in}" "${out}" PARENT_SCOPE)
    endif()
endfunction()

set(psb_asm_all "")
if(PSB_EXPORT_ASM)
    set(psb_asm_all ALL)
endif()
add_custom_target(asm ${psb_asm_all} COMMENT "Exporting assembly")

# Target properties copied verbatim when set on the original target.
set(PSB_ASM_MIRRORED_PROPERTIES
    CXX_STANDARD CXX_STANDARD_REQUIRED CXX_EXTENSIONS
    C_STANDARD C_STANDARD_REQUIRED C_EXTENSIONS
    POSITION_INDEPENDENT_CODE CXX_VISIBILITY_PRESET C_VISIBILITY_PRESET
    VISIBILITY_INLINES_HIDDEN COMPILE_FLAGS COMPILE_FEATURES)

function(psb_export_asm target)
    cmake_parse_arguments(ARG "" "OUTPUT_NAME" "SOURCES;OUTPUTS" ${ARGN})
    if(NOT TARGET ${target})
        message(FATAL_ERROR "psb_export_asm: '${target}' is not a target")
    endif()
    get_target_property(src_dir ${target} SOURCE_DIR)
    get_target_property(libs ${target} LINK_LIBRARIES)

    # Build the parallel lists sources / rel_outputs.
    set(sources "")
    set(rel_outputs "")
    if(ARG_SOURCES OR ARG_OUTPUTS)
        list(LENGTH ARG_SOURCES n_src)
        list(LENGTH ARG_OUTPUTS n_out)
        if(NOT n_src EQUAL n_out)
            message(FATAL_ERROR "psb_export_asm(${target}): ${n_src} SOURCES but ${n_out} OUTPUTS")
        endif()
        foreach(src IN LISTS ARG_SOURCES)
            cmake_path(ABSOLUTE_PATH src BASE_DIRECTORY "${src_dir}" NORMALIZE OUTPUT_VARIABLE abs_src)
            list(APPEND sources "${abs_src}")
        endforeach()
        set(rel_outputs ${ARG_OUTPUTS})
    else()
        get_target_property(target_sources ${target} SOURCES)
        foreach(src IN LISTS target_sources)
            if(NOT src MATCHES "\\.(c|cc|cpp|cxx|c\\+\\+|C|ispc)$")
                continue()
            endif()
            cmake_path(ABSOLUTE_PATH src BASE_DIRECTORY "${src_dir}" NORMALIZE OUTPUT_VARIABLE abs_src)
            cmake_path(RELATIVE_PATH abs_src BASE_DIRECTORY "${src_dir}" OUTPUT_VARIABLE rel)
            if(rel MATCHES "^\\.\\.")
                message(FATAL_ERROR "psb_export_asm(${target}): source '${abs_src}' is outside "
                                    "the target's source dir '${src_dir}' (use SOURCES/OUTPUTS)")
            endif()
            cmake_path(REPLACE_EXTENSION rel LAST_ONLY ".s" OUTPUT_VARIABLE rel_asm)
            if(ARG_OUTPUT_NAME)
                cmake_path(REPLACE_FILENAME rel_asm "${ARG_OUTPUT_NAME}.s" OUTPUT_VARIABLE rel_asm)
            endif()
            list(APPEND sources "${abs_src}")
            list(APPEND rel_outputs "${rel_asm}")
        endforeach()
    endif()

    set(outputs "")
    foreach(abs_src rel_asm IN ZIP_LISTS sources rel_outputs)
        set(out "${PSB_ASM_DIR}/${rel_asm}")
        get_property(taken GLOBAL PROPERTY PSB_ASM_OUTPUTS)
        if(out IN_LIST taken)
            message(FATAL_ERROR "psb_export_asm(${target}): '${abs_src}' maps to '${out}', "
                                "which is already produced by another registered source")
        endif()
        set_property(GLOBAL APPEND PROPERTY PSB_ASM_OUTPUTS "${out}")
        cmake_path(GET out PARENT_PATH out_dir)

        if(abs_src MATCHES "\\.ispc$")
            separate_arguments(ispc_flags UNIX_COMMAND "${CMAKE_ISPC_FLAGS}")
            set(ispc_config_flags "")
            foreach(config IN ITEMS Debug Release RelWithDebInfo MinSizeRel)
                string(TOUPPER ${config} CONFIG)
                separate_arguments(flags UNIX_COMMAND "${CMAKE_ISPC_FLAGS_${CONFIG}}")
                # $<SEMICOLON> keeps the list inside the generator expression intact;
                # COMMAND_EXPAND_LISTS splits it after evaluation.
                list(JOIN flags "$<SEMICOLON>" flags)
                list(APPEND ispc_config_flags "$<$<CONFIG:${config}>:${flags}>")
            endforeach()
            set(defs "$<TARGET_PROPERTY:${target},COMPILE_DEFINITIONS>")
            set(incs "$<TARGET_PROPERTY:${target},INCLUDE_DIRECTORIES>")
            set(raw "${CMAKE_CURRENT_BINARY_DIR}/psb_asm_raw/${rel_asm}")
            cmake_path(GET raw PARENT_PATH raw_dir)
            _psb_asm_finalize_command(finalize "${raw}" "${out}")
            add_custom_command(OUTPUT "${out}"
                COMMAND ${CMAKE_COMMAND} -E make_directory "${out_dir}" "${raw_dir}"
                COMMAND ${CMAKE_ISPC_COMPILER}
                        "$<$<BOOL:${defs}>:-D$<JOIN:${defs},;-D>>"
                        "$<$<BOOL:${incs}>:-I$<JOIN:${incs},;-I>>"
                        ${ispc_flags} ${ispc_config_flags}
                        "$<TARGET_PROPERTY:${target},COMPILE_OPTIONS>"
                        --emit-asm -o "${raw}" "${abs_src}"
                COMMAND ${finalize}
                DEPENDS "${abs_src}"
                COMMENT "Exporting assembly ${rel_asm}"
                VERBATIM COMMAND_EXPAND_LISTS)
            list(APPEND outputs "${out}")
            continue()
        endif()

        string(MAKE_C_IDENTIFIER "${target}_${rel_asm}" id)
        set(helper psb_asm_${id})
        add_library(${helper} OBJECT EXCLUDE_FROM_ALL "${abs_src}")
        set_target_properties(${helper} PROPERTIES EXPORT_COMPILE_COMMANDS OFF)
        target_compile_options(${helper} PRIVATE "$<TARGET_PROPERTY:${target},COMPILE_OPTIONS>")
        target_compile_definitions(${helper} PRIVATE "$<TARGET_PROPERTY:${target},COMPILE_DEFINITIONS>")
        target_include_directories(${helper} PRIVATE "$<TARGET_PROPERTY:${target},INCLUDE_DIRECTORIES>")
        if(libs)
            target_link_libraries(${helper} PRIVATE ${libs})
        endif()
        foreach(prop IN LISTS PSB_ASM_MIRRORED_PROPERTIES)
            get_target_property(value ${target} ${prop})
            if(NOT value STREQUAL "value-NOTFOUND")
                set_property(TARGET ${helper} PROPERTY ${prop} "${value}")
            endif()
        endforeach()
        # A generated source is produced by a custom command attached to <target>; build
        # <target> first so that the command does not also run for the helper (Makefile
        # generators would run it twice, possibly in parallel).
        get_source_file_property(generated "${abs_src}" GENERATED)
        if(generated)
            add_dependencies(${helper} ${target})
        endif()
        # Export-only flags last so they can override mirrored ones.
        target_compile_options(${helper} PRIVATE -S ${PSB_ASM_FLAGS_LIST})

        _psb_asm_finalize_command(finalize "$<TARGET_OBJECTS:${helper}>" "${out}")
        add_custom_command(OUTPUT "${out}"
            COMMAND ${CMAKE_COMMAND} -E make_directory "${out_dir}"
            COMMAND ${finalize}
            DEPENDS ${helper} "$<TARGET_OBJECTS:${helper}>"
            COMMENT "Exporting assembly ${rel_asm}"
            VERBATIM COMMAND_EXPAND_LISTS)
        list(APPEND outputs "${out}")
    endforeach()

    if(outputs)
        add_custom_target(asm_${target} DEPENDS ${outputs})
        add_dependencies(asm asm_${target})
    endif()
endfunction()
