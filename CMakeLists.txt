cmake_minimum_required(VERSION 3.22)

project(FluxFTP
    VERSION 1.0.0
    DESCRIPTION "FTP and SFTP client of the Flux family"
    LANGUAGES C CXX)

# The scripted test bench (src/app/devscript.*): off in the builds people get
option(FLUX_DEVTOOLS "Run FLUXFTP_SCRIPT scenarios" OFF)

# Where the releases are: the program looks for newer versions there and links to it
set(FLUX_REPOSITORY "pinkmoneyx-bigguys/flux-ftp" CACHE STRING "GitHub repository (owner/name)")

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
# The Qt kit uses the dynamic CRT; the static Rust library leaves the choice to us
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>DLL")
if (NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

find_package(Qt6 6.10 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 ShaderTools LinguistTools)
# QWindowKit (static) links to private modules of Qt
set(QT_NO_PRIVATE_MODULE_WARNING ON)
find_package(Qt6 6.10 REQUIRED COMPONENTS CorePrivate GuiPrivate QuickPrivate)
qt_standard_project_setup(REQUIRES 6.10
    I18N_SOURCE_LANGUAGE en
    I18N_TRANSLATED_LANGUAGES ru uk de es fr pt_BR pl zh_CN)
qt_policy(SET QTP0001 NEW)

# --- The Rust core ------------------------------------------------------------------------------
add_subdirectory(3rdparty/corrosion EXCLUDE_FROM_ALL)
corrosion_import_crate(
    MANIFEST_PATH ${PROJECT_SOURCE_DIR}/core/Cargo.toml
    CRATE_TYPES staticlib
    PROFILE $<IF:$<CONFIG:Debug>,dev,release>
    LOCKED)
target_include_directories(flux_ftp_core INTERFACE ${PROJECT_SOURCE_DIR}/core/include)

# --- QWindowKit: a window without the system frame, with native snapping, shadow and corners -----
set(QWINDOWKIT_BUILD_QUICK ON)
set(QWINDOWKIT_BUILD_WIDGETS OFF)
set(QWINDOWKIT_BUILD_STATIC ON)
set(QWINDOWKIT_ENABLE_STYLE_AGENT OFF)
set(QWINDOWKIT_INSTALL OFF)
add_subdirectory(3rdparty/qwindowkit EXCLUDE_FROM_ALL)

add_subdirectory(src/app)
add_subdirectory(src/installer)
