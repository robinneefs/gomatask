cmake_minimum_required(VERSION 3.21)
project(gomatask LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 DBus)

# Everything but main.cpp, shared by the app and the tests, so each source
# compiles once and a new file in src/ needs no line here.
file(GLOB gomatask_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM gomatask_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(gomatask_core STATIC ${gomatask_sources})
target_include_directories(gomatask_core PUBLIC src)
target_link_libraries(gomatask_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus)
target_compile_options(gomatask_core PUBLIC -Wall -Wextra)

add_executable(gomatask src/main.cpp src/resources.qrc)
target_link_libraries(gomatask PRIVATE gomatask_core)

# GomaBar's reader. Released from its own repository (bin/release-bar).
add_executable(gomabar reader/main.cpp)
target_link_libraries(gomabar PRIVATE gomatask_core)

# Draws the listing pictures; see tools/app-screenshots/make.sh.
add_executable(gomatask_shots EXCLUDE_FROM_ALL tools/app-screenshots/shots.cpp src/resources.qrc)
target_link_libraries(gomatask_shots PRIVATE gomatask_core)

include(CTest)
if(BUILD_TESTING)
  find_package(Qt6 REQUIRED COMPONENTS Test)
  # The tests load the real Main.qml, so they carry the resources too.
  add_executable(gomatask_tests tests/gomatask_tests.cpp src/resources.qrc)
  target_link_libraries(gomatask_tests PRIVATE gomatask_core Qt6::Test)
  add_test(NAME gomatask_tests COMMAND gomatask_tests)
  set_tests_properties(gomatask_tests PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)
endif()

# `cmake --install build --prefix ~/.local` puts the app in the launcher
# before it is packaged; a package installs the same files under /usr.
include(GNUInstallDirs)
install(TARGETS gomatask RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/gomatask.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES share/gomatask.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES share/gomatask-symbolic.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/symbolic/apps)
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/gomatask)
