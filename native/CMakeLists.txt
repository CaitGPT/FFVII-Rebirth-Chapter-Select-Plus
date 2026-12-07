cmake_minimum_required(VERSION 3.22)
project(ChapterSelectPlusNative LANGUAGES CXX)
# The address map library (third_party/rebirth_addr, MIT), in its own namespace.
set(CSP_ADDR_SOURCES third_party/rebirth_addr/rebirth_addr.cpp)
set(CSP_ADDR_DEFINES REBIRTH_ADDR_NAMESPACE=csp_addr NOMINMAX)
# The helper's decisions and its code search on their own, with no UE4SS: -DCSP_LOGIC_TESTS_ONLY=ON builds
# tests/logic_test.cpp and tests/sites_test.cpp (run on exe files) only.
option(CSP_LOGIC_TESTS_ONLY "Build only the offline tests" OFF)
if(CSP_LOGIC_TESTS_ONLY)
    add_executable(logic_test tests/logic_test.cpp)
    target_compile_features(logic_test PRIVATE cxx_std_20)
    add_executable(sites_test tests/sites_test.cpp ${CSP_ADDR_SOURCES})
    target_compile_features(sites_test PRIVATE cxx_std_17)
    target_compile_definitions(sites_test PRIVATE ${CSP_ADDR_DEFINES})
    target_include_directories(sites_test PRIVATE third_party/rebirth_addr)
    return()
endif()
# The mod itself, against the UE4SS 3.0.1 sources and an import library from a 3.0.1 build (as Simulator Stages).
add_library(ChapterSelectPlusNative SHARED src/main.cpp ${CSP_ADDR_SOURCES})
target_compile_features(ChapterSelectPlusNative PRIVATE cxx_std_23)
set_property(TARGET ChapterSelectPlusNative PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>DLL")
target_compile_definitions(ChapterSelectPlusNative PRIVATE UE_GAME UE_BUILD_SHIPPING PLATFORM_WINDOWS PLATFORM_MICROSOFT OVERRIDE_PLATFORM_HEADER_NAME=Windows UBT_COMPILED_PLATFORM=Win64 UNICODE _UNICODE NOMINMAX)
file(GLOB dependency_includes LIST_DIRECTORIES true "${UE4SS_SOURCE}/deps/first/*/include")
list(FILTER dependency_includes EXCLUDE REGEX "/Unreal/include$")
target_compile_definitions(ChapterSelectPlusNative PRIVATE ${CSP_ADDR_DEFINES})
target_include_directories(ChapterSelectPlusNative PRIVATE third_party/rebirth_addr
    "${UE4SS_SOURCE}/UE4SS/include" ${dependency_includes}
    "${IMGUI_SOURCE}" "${IMGUI_TEXT_EDIT_SOURCE}"
    "${UE4SS_SOURCE}/../../header-deps/zydis-v4.1.0/include"
    "${UE4SS_SOURCE}/../../header-deps/zydis-v4.1.0/dependencies/zycore/include"
    "${UEPSEUDO_SOURCE}/include" "${UEPSEUDO_SOURCE}/generated_include"
    "${UEPSEUDO_SOURCE}/include/Unreal" "${UEPSEUDO_SOURCE}/include/Unreal/Core")
target_link_libraries(ChapterSelectPlusNative PRIVATE "${UE4SS_IMPORT_LIB}")
set_target_properties(ChapterSelectPlusNative PROPERTIES OUTPUT_NAME main)
