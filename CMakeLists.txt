cmake_minimum_required(VERSION 3.16)

project(libiglLscm_mma_static LANGUAGES CXX)

include(FetchContent)
include("${CMAKE_CURRENT_LIST_DIR}/cmake/WolframLibraryLink.cmake")

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type" FORCE)
endif()

find_package(Eigen3 3.3 CONFIG QUIET)
if(NOT TARGET Eigen3::Eigen)
  message(STATUS "Eigen3 was not found locally. Fetching Eigen 3.4.0.")
  set(EIGEN_BUILD_DOC OFF CACHE BOOL "" FORCE)
  set(EIGEN_BUILD_TESTING OFF CACHE BOOL "" FORCE)
  FetchContent_Declare(
    eigen
    URL https://gitlab.com/libeigen/eigen/-/archive/3.4.0/eigen-3.4.0.tar.gz
    URL_HASH SHA256=8586084f71f9bde545ee7fa6d00288b264a2b7ac3607b974e54d13e7162c1c72
  )
  FetchContent_MakeAvailable(eigen)
endif()

add_library(libiglLscm_mma_static SHARED igl_lscm_wolfram.cpp)
target_compile_features(libiglLscm_mma_static PRIVATE cxx_std_17)
set_target_properties(libiglLscm_mma_static PROPERTIES
  OUTPUT_NAME "libiglLscm_mma_static"
  PREFIX ""
  POSITION_INDEPENDENT_CODE ON
)

target_include_directories(
  libiglLscm_mma_static
  PRIVATE
    "${WOLFRAM_LIBRARYLINK_INCLUDE_DIR}"
)
target_link_libraries(libiglLscm_mma_static PRIVATE Eigen3::Eigen)

# On GNU/Linux, keep the C++ runtime inside the LibraryLink module.
# Windows and macOS use their platform C++ runtime conventions.
if(CMAKE_CXX_COMPILER_ID STREQUAL "GNU" AND UNIX AND NOT APPLE)
  target_link_options(libiglLscm_mma_static PRIVATE -static-libstdc++ -static-libgcc)
endif()

set(wolfram_system_id "${WOLFRAM_SYSTEM_ID}" CACHE STRING
  "Wolfram SystemID used for LibraryResources output")
if(NOT wolfram_system_id)
  if(WIN32)
    set(wolfram_system_id "Windows-x86-64")
  elseif(APPLE)
    if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(arm64|aarch64|ARM64)$")
      set(wolfram_system_id "MacOSX-ARM64")
    else()
      set(wolfram_system_id "MacOSX-x86-64")
    endif()
  elseif(UNIX AND CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64)$")
    set(wolfram_system_id "Linux-x86-64")
  else()
    message(FATAL_ERROR "Set WOLFRAM_SYSTEM_ID for this platform.")
  endif()
endif()

set(resource_dir "${CMAKE_CURRENT_SOURCE_DIR}/LibraryResources/${wolfram_system_id}")
set_target_properties(libiglLscm_mma_static PROPERTIES
  LIBRARY_OUTPUT_DIRECTORY "${resource_dir}"
  RUNTIME_OUTPUT_DIRECTORY "${resource_dir}"
  ARCHIVE_OUTPUT_DIRECTORY "${resource_dir}"
)

if(CMAKE_STRIP AND CMAKE_BUILD_TYPE STREQUAL "Release")
  add_custom_command(TARGET libiglLscm_mma_static POST_BUILD
    COMMAND ${CMAKE_STRIP} --strip-debug $<TARGET_FILE:libiglLscm_mma_static>
    VERBATIM)
endif()
