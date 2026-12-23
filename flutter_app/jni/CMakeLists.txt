# libsihadir-security — native anti-tamper / anti-reverse-engineering untuk
# SIHADIR (Android). Dikompilasi Gradle melalui externalNativeBuild
# (android/app/build.gradle) dan dimuat oleh
# com.example.sihadir_mobile.MainActivity via System.loadLibrary("sihadir-security").

cmake_minimum_required(VERSION 3.18.1)
project("sihadir-security" LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_library(
    sihadir-security
    SHARED
    sihadir_security.cpp
)

# Ukur binary rilis: optimize untuk ukuran.
target_compile_options(sihadir-security PRIVATE -Oz)

find_library(log-lib log)
find_library(android-lib android)

target_link_libraries(
    sihadir-security
    ${log-lib}
    ${android-lib}
)
