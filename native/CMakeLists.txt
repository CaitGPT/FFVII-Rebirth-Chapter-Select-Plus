cmake_minimum_required(VERSION 3.22)
# ChapterSelectPlus.mod.dll. MOD_BASE: the Rebirth mod base (with its lua folder); STORY_STEPS: the Story Steps core's repository.
project(ChapterSelectPlus LANGUAGES CXX)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded")
set(MOD_BASE "" CACHE PATH "the Rebirth mod base")
set(STORY_STEPS "" CACHE PATH "the Story Steps core")
file(READ ../ChapterSelectPlus/Scripts/main.lua MAIN_LUA)
string(REGEX MATCH "local VERSION = (\"[0-9.]+\")" _ "${MAIN_LUA}")
set(CSP_VERSION ${CMAKE_MATCH_1})

add_subdirectory("${MOD_BASE}" modbase)
# What talks to the game, on its own, so it also compiles for the offline test without the Lua host
add_library(csp_parts OBJECT src/menu.cpp "${STORY_STEPS}/native/storysteps_native.cpp")
target_include_directories(csp_parts PUBLIC src "${STORY_STEPS}/native" "${MOD_BASE}/third_party/lua" PRIVATE "${MOD_BASE}/third_party/rebirth_addr")
target_compile_options(csp_parts PRIVATE /W4 /permissive-)
target_link_libraries(csp_parts PUBLIC rebirth_mod_base)

if(EXISTS "${MOD_BASE}/lua/game.cpp")
    if(NOT TARGET rebirth_lua)
        add_subdirectory("${MOD_BASE}/lua" modbase_lua)
    endif()
    add_library(ChapterSelectPlus SHARED src/mod.cpp)
    target_compile_definitions(ChapterSelectPlus PRIVATE CSP_VERSION=${CSP_VERSION})
    target_link_libraries(ChapterSelectPlus PRIVATE csp_parts rebirth_lua)
    set_target_properties(ChapterSelectPlus PROPERTIES OUTPUT_NAME "ChapterSelectPlus.mod")
    rebirth_relink_helper(ChapterSelectPlus)   # ChapterSelectPlus-reLink.dll: reLink starts the mod through it
else()
    message(WARNING "the mod base has no Lua host yet: only the offline tests are built")
endif()

# The Lua test: the shipped scripts and these C++ parts in a real Lua, without a game
file(GLOB LUA_SOURCES "${MOD_BASE}/third_party/lua/*.c")
set(CPP_LUA)
foreach(source ${LUA_SOURCES})   # copies, so this target's flags for them don't meet the host's
    get_filename_component(name ${source} NAME_WE)
    configure_file(${source} ${CMAKE_CURRENT_BINARY_DIR}/lua_test/${name}.cpp COPYONLY)
    list(APPEND CPP_LUA ${CMAKE_CURRENT_BINARY_DIR}/lua_test/${name}.cpp)
endforeach()
add_executable(parts_test tests/parts_test.cpp ${CPP_LUA})
set_source_files_properties(${CPP_LUA} PROPERTIES COMPILE_OPTIONS "/W0" COMPILE_DEFINITIONS "_CRT_SECURE_NO_WARNINGS")
target_link_libraries(parts_test PRIVATE csp_parts)
add_executable(sites_test tests/sites_test.cpp)
target_include_directories(sites_test PRIVATE "${MOD_BASE}/third_party/rebirth_addr")
target_link_libraries(sites_test PRIVATE rebirth_mod_base)
