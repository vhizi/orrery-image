cmake_minimum_required(VERSION 3.21)
project(devbox-check LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 REQUIRED COMPONENTS Quick)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(devbox-check main.cpp)
qt_add_qml_module(devbox-check URI DevboxCheck QML_FILES Main.qml)
target_link_libraries(devbox-check PRIVATE Qt6::Quick)
