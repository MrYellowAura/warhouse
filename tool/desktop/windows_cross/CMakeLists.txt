# Compiles windows/runner with MinGW. On Windows itself `flutter build windows`
# uses windows/CMakeLists.txt and Visual Studio instead.
cmake_minimum_required(VERSION 3.16)
project(warhouse_windows LANGUAGES C CXX RC)

set(ROOT ${CMAKE_CURRENT_SOURCE_DIR}/../../..)
set(ENGINE "" CACHE PATH "Folder with flutter_windows.h, .dll and the client wrapper")
set(VERSION "1.0.0" CACHE STRING "Version of the app")
string(REPLACE "." ";" PARTS "${VERSION}")
list(GET PARTS 0 MAJOR)
list(GET PARTS 1 MINOR)
list(GET PARTS 2 PATCH)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(W ${ENGINE}/cpp_client_wrapper)

add_executable(WarHouse WIN32
  ${ROOT}/windows/runner/flutter_window.cpp
  ${ROOT}/windows/runner/main.cpp
  ${ROOT}/windows/runner/utils.cpp
  ${ROOT}/windows/runner/win32_window.cpp
  ${ROOT}/windows/runner/Runner.rc
  manifest.rc
  ${W}/core_implementations.cc
  ${W}/standard_codec.cc
  ${W}/flutter_engine.cc
  ${W}/flutter_view_controller.cc)
target_include_directories(WarHouse PRIVATE
  ${ROOT}/windows ${ROOT}/windows/runner ${W}/include ${ENGINE})
target_compile_definitions(WarHouse PRIVATE
  UNICODE _UNICODE NOMINMAX FLUTTER_DESKTOP_LIBRARY
  # The resource compiler takes one level of quotes away.
  "$<$<COMPILE_LANGUAGE:CXX>:FLUTTER_VERSION=\"${VERSION}\">"
  "$<$<COMPILE_LANGUAGE:RC>:FLUTTER_VERSION=\\\"${VERSION}\\\">"
  FLUTTER_VERSION_MAJOR=${MAJOR}
  FLUTTER_VERSION_MINOR=${MINOR}
  FLUTTER_VERSION_PATCH=${PATCH}
  FLUTTER_VERSION_BUILD=0)
target_link_options(WarHouse PRIVATE -municode -static -s -Wl,--gc-sections)
target_link_libraries(WarHouse PRIVATE ${ENGINE}/flutter_windows.dll dwmapi)
