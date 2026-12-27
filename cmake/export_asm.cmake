# Assembly export: `cmake --build build --target asm` writes the compiler's assembly for
# every target registered with psb_export_asm(). See "Assembly export" in the README.

option(PSB_EXPORT_ASM "Build the assembly export as part of the default build" OFF)
option(PSB_ASM_DEMANGLE "Demangle C++ symbols in the exported assembly (c++filt)" ON)
set(PSB_ASM_DIR "${CMAKE_BINARY_DIR}/asm" CACHE PATH "Directory receiving the exported assembly")
set(PSB_ASM_FLAGS "" CACHE STRING "Extra flags for the assembly export only (space-separated)")
separate_arguments(PSB_ASM_FLAGS_LIST UNIX_COMMAND "${PSB_ASM_FLAGS}")

if(PSB_ASM_DEMANGLE)
    find_program(PSB_CXXFILT NAMES c++filt llvm-cxxfilt DOC "C++ demangler for the assembly export")
    if(NOT PSB_CXXFILT)
        message(WARNING "No c++filt/llvm-cxxfilt found; the exported assembly keeps mangled names.")
    endif()
endif()

if(PSB_EXPORT_ASM)
    add_custom_target(asm ALL)
else()
    add_custom_target(asm)
endif()

# psb_export_asm(<target> OUTPUT_NAME <name>)
#   Export every source <dir>/<file> of <target> to ${PSB_ASM_DIR}/<dir>/<name>.s.
# psb_export_asm(<target> SOURCES <src>... OUTPUTS <file.s>...)
#   Export only these sources, the i-th one to ${PSB_ASM_DIR}/<i-th output>.
# Call it after <target> is fully set up.
function(psb_export_asm target)
    cmake_parse_arguments(ARG "" "OUTPUT_NAME" "SOURCES;OUTPUTS" ${ARGN})
    if(ARG_OUTPUT_NAME)
        get_target_property(ARG_SOURCES ${target} SOURCES)
        list(TRANSFORM ARG_SOURCES REPLACE "[^/]+$" "${ARG_OUTPUT_NAME}.s" OUTPUT_VARIABLE ARG_OUTPUTS)
    endif()

    set(outputs "")
    foreach(src file IN ZIP_LISTS ARG_SOURCES ARG_OUTPUTS)
        cmake_path(ABSOLUTE_PATH src BASE_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")
        if(src MATCHES "\\.ispc$")
            _psb_export_ispc(${target} "${src}" "${file}")
        else()
            _psb_export_cxx(${target} "${src}" "${file}")
        endif()
        list(APPEND outputs "${PSB_ASM_DIR}/${file}")
    endforeach()
    add_custom_target(asm_${target} DEPENDS ${outputs})
    add_dependencies(asm asm_${target})
endfunction()

# C++: compile the source again in an object library that has the flags of <target> plus -S,
# so the assembly is that of the code the benchmark runs.
function(_psb_export_cxx target src file)
    string(MAKE_C_IDENTIFIER "psb_asm_${target}_${file}" helper)
    add_library(${helper} OBJECT EXCLUDE_FROM_ALL "${src}")
    set_target_properties(${helper} PROPERTIES EXPORT_COMPILE_COMMANDS OFF)
    target_compile_definitions(${helper} PRIVATE $<TARGET_PROPERTY:${target},COMPILE_DEFINITIONS>)
    target_include_directories(${helper} PRIVATE $<TARGET_PROPERTY:${target},INCLUDE_DIRECTORIES>)
    target_compile_options(${helper} PRIVATE
        $<TARGET_PROPERTY:${target},COMPILE_OPTIONS> -S ${PSB_ASM_FLAGS_LIST})
    get_target_property(libs ${target} LINK_LIBRARIES)
    if(libs)
        target_link_libraries(${helper} PRIVATE ${libs})
    endif()
    # Let <target> generate the source, so that the generator does not run twice.
    get_source_file_property(generated "${src}" GENERATED)
    if(generated)
        add_dependencies(${helper} ${target})
    endif()

    _psb_asm_output_command(write "$<TARGET_OBJECTS:${helper}>" "${file}")
    add_custom_command(OUTPUT "${PSB_ASM_DIR}/${file}"
        COMMAND ${write}
        DEPENDS ${helper} "$<TARGET_OBJECTS:${helper}>"
        COMMENT "Exporting assembly ${file}"
        VERBATIM COMMAND_EXPAND_LISTS)
endfunction()

# ISPC: run the compiler directly, because CMake always passes --emit-obj after the
# target's own flags.
function(_psb_export_ispc target src file)
    string(TOUPPER "${CMAKE_BUILD_TYPE}" config)
    separate_arguments(flags UNIX_COMMAND "${CMAKE_ISPC_FLAGS} ${CMAKE_ISPC_FLAGS_${config}}")
    set(defs "$<TARGET_PROPERTY:${target},COMPILE_DEFINITIONS>")
    set(incs "$<TARGET_PROPERTY:${target},INCLUDE_DIRECTORIES>")
    set(raw "${CMAKE_CURRENT_BINARY_DIR}/psb_asm_raw/${file}")
    cmake_path(GET raw PARENT_PATH raw_dir)

    _psb_asm_output_command(write "${raw}" "${file}")
    add_custom_command(OUTPUT "${PSB_ASM_DIR}/${file}"
        COMMAND ${CMAKE_COMMAND} -E make_directory "${raw_dir}"
        COMMAND ${CMAKE_ISPC_COMPILER}
                "$<$<BOOL:${defs}>:-D$<JOIN:${defs},;-D>>" "$<$<BOOL:${incs}>:-I$<JOIN:${incs},;-I>>"
                ${flags} "$<TARGET_PROPERTY:${target},COMPILE_OPTIONS>"
                --emit-asm -o "${raw}" "${src}"
        COMMAND ${write}
        DEPENDS "${src}"
        COMMENT "Exporting assembly ${file}"
        VERBATIM COMMAND_EXPAND_LISTS)
endfunction()

# Set <var> to the arguments of the COMMAND that writes the compiler output <in> to ${PSB_ASM_DIR}/<file>.
function(_psb_asm_output_command var in file)
    set(out "${PSB_ASM_DIR}/${file}")
    cmake_path(GET out PARENT_PATH out_dir)
    set(mkdir ${CMAKE_COMMAND} -E make_directory "${out_dir}" COMMAND)
    if(PSB_ASM_DEMANGLE AND PSB_CXXFILT)
        set(${var} ${mkdir} ${CMAKE_COMMAND} -DCXXFILT=${PSB_CXXFILT} "-DASM_IN=${in}" "-DASM_OUT=${out}"
                   -P "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/demangle_asm.cmake" PARENT_SCOPE)
    else()
        set(${var} ${mkdir} ${CMAKE_COMMAND} -E copy "${in}" "${out}" PARENT_SCOPE)
    endif()
endfunction()
