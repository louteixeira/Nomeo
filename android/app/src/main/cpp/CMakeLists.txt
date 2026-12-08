# Wraps the prebuilt Cactus static library (release 4.2.2) into a shared
# library that Dart opens with DynamicLibrary.open('libnomeo_cactus.so').
cmake_minimum_required(VERSION 3.22.1)
project(nomeo_cactus LANGUAGES C CXX)

add_library(nomeo_cactus SHARED nomeo_cactus.cpp)
target_link_options(nomeo_cactus PRIVATE -Wl,-z,max-page-size=16384)

# Cactus ships Android builds for arm64 only. Other ABIs get an empty stub,
# so the app opens and shows "Mirage failed to load" instead of crashing.
set(CACTUS_A ${CMAKE_CURRENT_SOURCE_DIR}/../../../../../native/android-arm64/libcactus.a)
if(ANDROID_ABI STREQUAL "arm64-v8a")
  if(NOT EXISTS ${CACTUS_A})
    message(FATAL_ERROR "Cactus engine missing. Run: dart run tool/fetch_binaries.dart")
  endif()
  add_library(cactus_static STATIC IMPORTED)
  set_target_properties(cactus_static PROPERTIES IMPORTED_LOCATION ${CACTUS_A})
  # --whole-archive keeps every cactus_* symbol even though nothing in this
  # library calls them; Dart looks them up at run time.
  target_link_libraries(nomeo_cactus
    -Wl,--whole-archive cactus_static -Wl,--no-whole-archive
    log m)
else()
  message(WARNING "No Cactus build for ${ANDROID_ABI}: building a stub.")
endif()
