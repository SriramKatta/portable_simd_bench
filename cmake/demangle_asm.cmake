# Script mode helper for psb_export_asm (see export_asm.cmake):
#   cmake -DCXXFILT=<c++filt> -DASM_IN=<file> -DASM_OUT=<file> -P demangle_asm.cmake
# Writes ASM_IN to ASM_OUT with every mangled C++ symbol replaced by its demangled name.
foreach(var CXXFILT ASM_IN ASM_OUT)
    if(NOT DEFINED ${var})
        message(FATAL_ERROR "demangle_asm.cmake: ${var} is not set")
    endif()
endforeach()
execute_process(COMMAND "${CXXFILT}"
                INPUT_FILE "${ASM_IN}" OUTPUT_FILE "${ASM_OUT}"
                RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "demangle_asm.cmake: '${CXXFILT}' failed on '${ASM_IN}' (${rc})")
endif()
