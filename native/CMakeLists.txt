# Builds the shared library described in warhouse_native.h.
#
# Run through tool/desktop/build.sh or tool/android/build_native.sh, which fetches the libraries it is made of:
#   miniaudio      sound            public domain or MIT-0
#   libdatachannel connections      MPL 2.0 (with libjuice, usrsctp and plog)
#   Mbed TLS       their encryption Apache 2.0
cmake_minimum_required(VERSION 3.16)
project(warhouse_native LANGUAGES C CXX)

set(DEPS "" CACHE PATH "Folder with the sources of the libraries")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_C_VISIBILITY_PRESET hidden)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)
add_compile_options(-ffunction-sections -fdata-sections)

set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(USE_MBEDTLS ON CACHE BOOL "" FORCE)
set(NO_WEBSOCKET ON CACHE BOOL "" FORCE)
set(NO_MEDIA ON CACHE BOOL "" FORCE)
set(NO_EXAMPLES ON CACHE BOOL "" FORCE)
set(NO_TESTS ON CACHE BOOL "" FORCE)
add_subdirectory(${DEPS}/libdatachannel libdatachannel EXCLUDE_FROM_ALL)

add_library(warhouse_native SHARED rtc.cpp)
if(NOT ANDROID)
  # Android plays its sounds through a plugin.
  target_sources(warhouse_native PRIVATE audio.cpp)
endif()
target_include_directories(warhouse_native PRIVATE ${DEPS}/miniaudio)
target_compile_definitions(warhouse_native PRIVATE RTC_STATIC)
target_link_libraries(warhouse_native PRIVATE LibDataChannel::LibDataChannelStatic)
if(WIN32)
  # usrsctp counts on macros that the headers of MinGW leave out.
  target_compile_options(usrsctp PRIVATE
    "SHELL:-include ${CMAKE_CURRENT_SOURCE_DIR}/minmax.h")
  set_target_properties(warhouse_native PROPERTIES PREFIX "")
  target_link_options(warhouse_native PRIVATE -static -s -Wl,--gc-sections)
elseif(ANDROID)
  target_link_options(warhouse_native PRIVATE
    -s -Wl,--gc-sections -Wl,--exclude-libs,ALL -Wl,--icf=all)
  target_link_libraries(warhouse_native PRIVATE dl m)
else()
  target_link_options(warhouse_native PRIVATE
    -static-libstdc++ -static-libgcc -s -Wl,--gc-sections -Wl,--exclude-libs,ALL)
  target_link_libraries(warhouse_native PRIVATE dl pthread m)
endif()
