cmake_minimum_required(VERSION 3.22.1)
project(marphysics CXX C)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_library(native_app_glue STATIC
    ${ANDROID_NDK}/sources/android/native_app_glue/android_native_app_glue.c)
target_include_directories(native_app_glue PUBLIC
    ${ANDROID_NDK}/sources/android/native_app_glue)

find_package(OpenXR REQUIRED CONFIG)

add_library(marphysics SHARED main.cpp)
target_compile_options(marphysics PRIVATE -O2 -Wall -Wno-unused-variable -Wno-missing-braces)
set(CMAKE_SHARED_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} -u ANativeActivity_onCreate")
target_link_libraries(marphysics
    native_app_glue OpenXR::openxr_loader
    android log EGL GLESv3 m)
