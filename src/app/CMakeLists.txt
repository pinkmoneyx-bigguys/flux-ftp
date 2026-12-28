file(GLOB_RECURSE fluxQmlFiles CONFIGURE_DEPENDS RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} qml/*.qml)

set_source_files_properties(qml/Theme.qml qml/Icons.qml qml/Format.qml qml/Session.qml qml/Options.qml
    PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_executable(FluxFTP WIN32 main.cpp app.rc app.manifest)
qt_add_qml_module(FluxFTP
    URI FluxFtp
    VERSION 1.0
    QML_FILES ${fluxQmlFiles}
    RESOURCES qml/fonts/Geist-Variable.ttf qml/fonts/GeistMono-Variable.ttf qml/fonts/OFL-Geist.txt
    SOURCES
        singleinstance.h singleinstance.cpp
        backend/core.h backend/core.cpp backend/coremessages.h
        backend/desktop.h backend/desktop.cpp
        backend/foldertree.h backend/foldertree.cpp
        backend/languages.h backend/languages.cpp
        backend/filepane.h backend/filepane.cpp
        backend/transfermodel.h backend/transfermodel.cpp
        backend/systemprefs.h backend/systemprefs.cpp
        backend/uisettings.h backend/uisettings.cpp
        backend/updater.h backend/updater.cpp
)
if (FLUX_DEVTOOLS)
    target_sources(FluxFTP PRIVATE devscript.h devscript.cpp)
    target_compile_definitions(FluxFTP PRIVATE FLUX_DEVTOOLS)
endif()

# The strings in the code are English; flux_en holds only the plural forms. The "update_translations" target
# refreshes the .ts files.
qt_add_translations(FluxFTP
    TS_FILE_DIR ${PROJECT_SOURCE_DIR}/i18n
    TS_FILE_BASE flux
    RESOURCE_PREFIX /i18n
    LUPDATE_OPTIONS -no-obsolete -locations none
)

qt_add_shaders(FluxFTP "fluxftp_shaders"
    PREFIX "/flux"
    BASE ${CMAKE_CURRENT_SOURCE_DIR}
    FILES ${CMAKE_CURRENT_SOURCE_DIR}/shaders/channel.frag
)

string(REPLACE "." "," fluxVersionCommas "${PROJECT_VERSION},0")
set_source_files_properties(app.rc PROPERTIES
    COMPILE_DEFINITIONS "FLUX_VERSION_COMMAS=${fluxVersionCommas};FLUX_VERSION_TEXT=\"${PROJECT_VERSION}\""
    OBJECT_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/icons/fluxftp.ico)

target_include_directories(FluxFTP PRIVATE ${CMAKE_CURRENT_SOURCE_DIR} ${CMAKE_CURRENT_SOURCE_DIR}/backend)
target_compile_definitions(FluxFTP PRIVATE FLUXFTP_VERSION="${PROJECT_VERSION}" FLUX_REPOSITORY="${FLUX_REPOSITORY}" UNICODE _UNICODE NOMINMAX)
target_compile_options(FluxFTP PRIVATE /utf-8 /W3)
target_link_libraries(FluxFTP PRIVATE Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::GuiPrivate
    QWindowKit::Quick flux_ftp_core Shell32 Ole32 User32 Advapi32 PowrProf bcrypt)
