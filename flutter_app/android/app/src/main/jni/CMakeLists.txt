cmake_minimum_required(VERSION 3.18.1)

# Library anti-tamper native untuk Flutter SIHADIR (Android).
# Dibangun sebagai shared library .so yang dimuat MainActivity via System.loadLibrary.

project("sihadir-security" LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# Build release dipersingkat: tanpa debug info, tanpa simbol yang tidak perlu.
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type" FORCE)
endif()

# --------------------------------------------------------------------------- #
# Target library
# --------------------------------------------------------------------------- #
add_library(sihadir-security SHARED
    security-native.cpp
)

target_include_directories(sihadir-security PRIVATE
    ${ANDROID_NDK}/sources/android/support/include
)

target_link_libraries(sihadir-security
    android
    log
)

# Obfuscasi simbol dan hilangkan informasi debugging agar reverse engineering lebih sulit.
target_compile_options(sihadir-security PRIVATE
    -O2
    -ffunction-sections
    -fdata-sections
    -fvisibility=hidden
    -Wall
    -Wextra
)

target_link_options(sihadir-security PRIVATE
    -Wl,--gc-sections
    -Wl,-s
    -Wl,--strip-all
)

# Pastikan library bernama libsihadir-security.so (tidak ada prefix 'lib' tambahan dari CMake).
set_target_properties(sihadir-security PROPERTIES
    PREFIX "lib"
    OUTPUT_NAME "sihadir-security"
)
