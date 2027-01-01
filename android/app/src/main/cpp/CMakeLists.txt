cmake_minimum_required(VERSION 3.22)
project(navi_signs CXX)

add_library(navi_signs SHARED sign_behind.cpp sign_cut.cpp sign_jni.cpp sign_net.cpp sign_patch.cpp sign_photo.cpp sign_plate.cpp sign_reader.cpp sign_rings.cpp sign_shapes.cpp)
set_target_properties(navi_signs PROPERTIES CXX_STANDARD 17 CXX_STANDARD_REQUIRED ON CXX_VISIBILITY_PRESET hidden)
# Fast also in a debug build: a picture would take seconds otherwise.
target_compile_options(navi_signs PRIVATE -O3 -ffast-math -fno-rtti -Wall -Wextra)
# Phones with memory pages of 16 KB.
target_link_options(navi_signs PRIVATE -Wl,-z,max-page-size=16384 -Wl,--gc-sections)
