# Flux FTP's setup for Windows, as Flux Torrent's (see scripts/package.ps1):
#   flux_setup_stub   the setup's first stage: no dependencies (static runtime); unpacks what fluxpack put after it
#   fluxpack          makes the setup: the stub, then the deployed program packed (payload.h)
#   FluxFTPSetup  the setup's interface, in Flux's look; it runs on the program's own Qt from the unpacked
#                     files, and stays in the installed folder as the uninstaller

set(FLUX_VERSION ${PROJECT_VERSION})
set(FLUX_VERSION_MAJOR ${PROJECT_VERSION_MAJOR})
set(FLUX_VERSION_MINOR ${PROJECT_VERSION_MINOR})
set(FLUX_VERSION_PATCH ${PROJECT_VERSION_PATCH})
set(FLUX_ICON "${PROJECT_SOURCE_DIR}/src/app/icons/fluxftp.ico")

# ---- fluxpack
add_executable(fluxpack fluxpack.cpp payload.h)
target_compile_definitions(fluxpack PRIVATE UNICODE _UNICODE)
target_link_libraries(fluxpack PRIVATE Cabinet)

# ---- the stub
set(FLUX_INTERNAL_NAME "FluxFTPSetupStub")
set(FLUX_MANIFEST_RESOURCE "1 24 \"${CMAKE_CURRENT_SOURCE_DIR}/stub.manifest\"")
configure_file(installer.rc.in "${CMAKE_CURRENT_BINARY_DIR}/stub.rc" @ONLY)
add_executable(flux_setup_stub WIN32 stub.cpp payload.h "${CMAKE_CURRENT_BINARY_DIR}/stub.rc")
set_property(TARGET flux_setup_stub PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded")
target_compile_definitions(flux_setup_stub PRIVATE UNICODE _UNICODE)
# the manifest is our own (stub.manifest): per-user, no administrator rights
# the libraries it is linked to are taken from System32, not from the folder the setup lies in
target_link_options(flux_setup_stub PRIVATE /MANIFEST:NO /DEPENDENTLOADFLAG:0x800)
target_link_libraries(flux_setup_stub PRIVATE Cabinet Gdiplus Dwmapi Shell32 Ole32 User32)

# ---- the interface
set(FLUX_INTERNAL_NAME "FluxFTPSetup")
set(FLUX_MANIFEST_RESOURCE "")
configure_file(installer.rc.in "${CMAKE_CURRENT_BINARY_DIR}/setup.rc" @ONLY)
qt_add_executable(FluxFTPSetup WIN32 ui/main.cpp "${CMAKE_CURRENT_BINARY_DIR}/setup.rc")
set_source_files_properties(ui/qml/Main.qml PROPERTIES QT_RESOURCE_ALIAS Main.qml)
set_source_files_properties(ui/qml/Strings.js PROPERTIES QT_RESOURCE_ALIAS Strings.js)
qt_add_qml_module(FluxFTPSetup
    URI FluxFTPSetup
    VERSION 1.0
    QML_FILES ui/qml/Main.qml ui/qml/Strings.js
    SOURCES ui/setup.cpp ui/setup.h
)
qt_add_resources(FluxFTPSetup "fluxsetup_fonts"
    PREFIX "/fluxsetup/fonts"
    BASE "${PROJECT_SOURCE_DIR}/src/app/qml/fonts"
    FILES
        "${PROJECT_SOURCE_DIR}/src/app/qml/fonts/Geist-Variable.ttf"
        "${PROJECT_SOURCE_DIR}/src/app/qml/fonts/GeistMono-Variable.ttf"
)
target_include_directories(FluxFTPSetup PRIVATE ui)
target_compile_definitions(FluxFTPSetup PRIVATE UNICODE _UNICODE FLUX_VERSION="${FLUX_VERSION}")
target_link_libraries(FluxFTPSetup PRIVATE Qt6::Quick Qt6::Qml QWindowKit::Quick Shell32 Ole32 Advapi32 Uuid)
# the MSVC manifest asks for no administrator rights (a name with "setup" would otherwise make Windows ask)
target_link_options(FluxFTPSetup PRIVATE "/MANIFESTUAC:level='asInvoker' uiAccess='false'")

foreach(target fluxpack flux_setup_stub FluxFTPSetup)
    target_compile_features(${target} PRIVATE cxx_std_20)
    target_compile_options(${target} PRIVATE /utf-8 /W3)
endforeach()
