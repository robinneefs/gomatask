cmake_minimum_required(VERSION 3.21)
project(gomabar LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick DBus)

file(GLOB sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
add_executable(gomabar reader/main.cpp ${sources})
target_include_directories(gomabar PRIVATE src)
target_link_libraries(gomabar PRIVATE Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::DBus)

include(GNUInstallDirs)
install(TARGETS gomabar RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
