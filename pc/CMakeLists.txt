# SteamVR / Windows build with Visual Studio (single .exe, no OpenXR loader DLL):
#   cmake -S pc -B build-pc -A x64 && cmake --build build-pc --config Release
cmake_minimum_required(VERSION 3.16)
project(marPhysics1 CXX)
set(CMAKE_CXX_STANDARD 17)
set(ROOT ${CMAKE_CURRENT_SOURCE_DIR}/..)
add_executable(marPhysics1 WIN32 ${ROOT}/app/src/main/cpp/main.cpp)
target_include_directories(marPhysics1 PRIVATE ${ROOT}/third_party/openxr/include)
target_compile_definitions(marPhysics1 PRIVATE _CRT_SECURE_NO_WARNINGS)
target_link_libraries(marPhysics1 PRIVATE opengl32 gdi32 user32 advapi32)
