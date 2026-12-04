include_guard(DIRECTORY)

set(WOLFRAM_LIBRARYLINK_INCLUDE_DIR "" CACHE PATH
  "Directory containing WolframLibrary.h")
set(WOLFRAM_INSTALLATION_DIR "" CACHE PATH
  "Wolfram installation directory, used to find LibraryLink headers")

if(NOT WOLFRAM_LIBRARYLINK_INCLUDE_DIR)
  if(WOLFRAM_INSTALLATION_DIR)
    set(_wolfram_candidates
      "${WOLFRAM_INSTALLATION_DIR}/SystemFiles/IncludeFiles/C")
  else()
    set(_wolfram_candidates "")
    foreach(_wolfram_executable_name IN ITEMS WolframKernel MathKernel wolframscript)
      unset(_wolfram_executable CACHE)
      unset(_wolfram_executable)
      find_program(_wolfram_executable NAMES "${_wolfram_executable_name}")
      if(_wolfram_executable)
        get_filename_component(_wolfram_executable_real "${_wolfram_executable}" REALPATH)
        get_filename_component(_wolfram_executables_dir "${_wolfram_executable_real}" DIRECTORY)
        get_filename_component(_wolfram_installation_dir "${_wolfram_executables_dir}" DIRECTORY)
        list(APPEND _wolfram_candidates
          "${_wolfram_installation_dir}/SystemFiles/IncludeFiles/C")
      endif()
    endforeach()
  endif()
  foreach(_wolfram_candidate IN LISTS _wolfram_candidates)
    if(EXISTS "${_wolfram_candidate}/WolframLibrary.h")
      set(WOLFRAM_LIBRARYLINK_INCLUDE_DIR "${_wolfram_candidate}")
      break()
    endif()
  endforeach()
endif()

if(NOT EXISTS "${WOLFRAM_LIBRARYLINK_INCLUDE_DIR}/WolframLibrary.h")
  message(FATAL_ERROR
    "Could not locate WolframLibrary.h. Set "
    "-DWOLFRAM_INSTALLATION_DIR=/path/to/Wolfram or "
    "-DWOLFRAM_LIBRARYLINK_INCLUDE_DIR=/path/to/SystemFiles/IncludeFiles/C.")
endif()

message(STATUS "Wolfram LibraryLink headers: ${WOLFRAM_LIBRARYLINK_INCLUDE_DIR}")
