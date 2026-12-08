// Near-empty translation unit: the library exists to re-export libcactus.a
// (see CMakeLists.txt). Being C++ makes the linker pull in libc++, which
// libcactus.a needs.
extern "C" __attribute__((visibility("default"))) int nomeo_cactus_abi(void) {
  return 4;  // Cactus release major version this was built against.
}
