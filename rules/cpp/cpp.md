---
paths:
  - "**/*.cpp"
  - "**/*.hpp"
  - "**/*.cc"
  - "**/*.hh"
  - "**/*.cxx"
  - "**/*.h"
  - "**/CMakeLists.txt"
---
# C++

Base rules: `common/engineering.md`. Detail → `cpp-coding-standards` and `cpp-testing` skills; build failures → `cpp-build-resolver` agent.

**Toolchain here**: MSVC is primary (VS Build Tools 2022 and VS 2026; `cl` is off PATH, enter it via `vsdev` in pwsh). MSYS2 `g++` is also on PATH, as are `cmake` and `ctest`. **Not installed**: `clang-format`, `clang-tidy`, `cppcheck`, `lcov`, so confirm before relying on them. Generator gotchas → `reference_windows_native_toolchain` memory.

## Style

- Modern C++17/20/23 over C-style: `auto` when the type is obvious, `constexpr` constants, structured bindings.
- RAII everywhere. No raw `new`/`delete`/`malloc`/`free`; `std::unique_ptr` for ownership, `std::shared_ptr` only when ownership is truly shared, `std::make_unique`/`std::make_shared`.
- Rule of Zero by default; define any of destructor/copy/move and you define all five.
- Small types by value, large by `const&`; return by value (RVO); move into sink parameters.
- Errors: exceptions for the exceptional, `std::optional` for maybe-absent, `std::expected` (C++23) for expected failure.
- Naming: types `PascalCase`; functions follow the project (`snake_case` or `camelCase`); constants `kPascalCase` or `UPPER_SNAKE_CASE`; namespaces lowercase; members `name_` or `m_name`.
- Format with `clang-format` where available.

## Safety

`std::array`/`std::vector` over C arrays · `std::string` over `char*` · never `strcpy`/`strcat`/`sprintf` (use `std::format` or `fmt`) · `.at()` where bounds matter · avoid `reinterpret_cast` · initialize every variable · no signed overflow · no null or dangling dereference.

## Build & test

Visual Studio generators are multi-config, so pass the config to both steps:

```bash
cmake -B build && cmake --build build --config Release
ctest --test-dir build -C Release --output-on-failure
```

- Tests: GoogleTest/gmock under CTest. Before commit: format check, static analysis where installed, build, ctest.
- **Sanitizers.** MSVC: ASan only (no UBSan). Add `/fsanitize=address` via `target_compile_options`, because setting `CMAKE_CXX_FLAGS` on the command line replaces MSVC's default `/EHsc`. Build `RelWithDebInfo`, since `Debug` adds `/RTC1` and ASan rejects it. Run ctest from a `vsdev` shell so the ASan runtime DLL resolves. GCC/Clang: `-fsanitize=address,undefined`.
- **Coverage**: GCC/Clang only (`--coverage` + `lcov`, not installed). No MSVC coverage CLI is set up here.
