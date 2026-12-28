cmake_minimum_required(VERSION 3.22)

project(FluxFTP
    VERSION 0.1.0
    DESCRIPTION "FTP-клиент семейства Flux"
    LANGUAGES C CXX)

# Сценарный стенд проверок (src/app/devscript.*): в сборке для людей выключен
option(FLUX_DEVTOOLS "Сценарии FLUXFTP_SCRIPT" OFF)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
# Готовый Qt использует динамический CRT; статическая библиотека Rust оставляет выбор нам
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>DLL")
if (NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

find_package(Qt6 6.10 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2 ShaderTools)
# QWindowKit (статический) связывается с закрытыми модулями Qt
set(QT_NO_PRIVATE_MODULE_WARNING ON)
find_package(Qt6 6.10 REQUIRED COMPONENTS CorePrivate GuiPrivate QuickPrivate)
qt_standard_project_setup(REQUIRES 6.10)
qt_policy(SET QTP0001 NEW)

# --- Ядро на Rust -----------------------------------------------------------------------------
add_subdirectory(3rdparty/corrosion EXCLUDE_FROM_ALL)
corrosion_import_crate(
    MANIFEST_PATH ${PROJECT_SOURCE_DIR}/core/Cargo.toml
    CRATE_TYPES staticlib
    PROFILE $<IF:$<CONFIG:Debug>,dev,release>
    LOCKED)
target_include_directories(flux_ftp_core INTERFACE ${PROJECT_SOURCE_DIR}/core/include)

# --- QWindowKit: окно без рамки, но с родными прилипанием, тенью и скруглением ------------------
set(QWINDOWKIT_BUILD_QUICK ON)
set(QWINDOWKIT_BUILD_WIDGETS OFF)
set(QWINDOWKIT_BUILD_STATIC ON)
set(QWINDOWKIT_ENABLE_STYLE_AGENT OFF)
set(QWINDOWKIT_INSTALL OFF)
add_subdirectory(3rdparty/qwindowkit EXCLUDE_FROM_ALL)

add_subdirectory(src/app)
add_subdirectory(src/installer)
