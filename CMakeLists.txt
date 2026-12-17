cmake_minimum_required(VERSION 3.24)
project(MihomoPlugin VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.12 REQUIRED COMPONENTS Core Gui Qml Quick)
if(NOT Qt6_VERSION VERSION_LESS "6.13.0")
    message(FATAL_ERROR "The host Qt contract is pinned to Qt 6.12.x")
endif()

qt_standard_project_setup()
qt_policy(SET QTP0001 NEW)
qt_policy(SET QTP0004 NEW)

add_compile_definitions(NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
if(MSVC)
    add_compile_options(/utf-8 /EHsc /W3)
endif()

add_library(mihomo_core STATIC
    src/core/MihomoModels.h
    src/core/MihomoModels.cpp
    src/core/LanDetector.h
    src/core/LanDetector.cpp
    src/core/SystemProxy.h
    src/core/SystemProxy.cpp
    src/core/YamlMerger.h
    src/core/YamlMerger.cpp
    src/core/MihomoProcess.h
    src/core/MihomoProcess.cpp
    src/core/MihomoApiClient.h
    src/core/MihomoApiClient.cpp
    src/core/ThemeData.h
    src/ui/ThemeObject.h
    src/ui/ThemeObject.cpp
)
target_include_directories(mihomo_core PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/src")
target_link_libraries(mihomo_core PUBLIC
    Qt6::Core
    Qt6::Gui
    ws2_32
    iphlpapi
    winhttp
    wininet
    dnsapi
    user32
    advapi32
)
if(MSVC)
    set_target_properties(mihomo_core PROPERTIES
        MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>DLL"
    )
endif()

qt_add_executable(MihomoPlugin WIN32
    src/main.cpp
    src/protocol/Protocol.h
    src/protocol/Protocol.cpp
    src/ui/ProxyModels.h
    src/ui/ProxyModels.cpp
    src/ui/AppController.h
    src/ui/AppController.cpp
    assets/app.rc
)
target_include_directories(MihomoPlugin PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/src")
target_link_libraries(MihomoPlugin PRIVATE
    mihomo_core
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    user32
    shell32
    comdlg32
    ole32
    advapi32
)
if(MSVC)
    target_link_options(MihomoPlugin PRIVATE /SUBSYSTEM:WINDOWS /ENTRY:mainCRTStartup)
    set_target_properties(MihomoPlugin PROPERTIES
        MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>DLL"
    )
endif()

qt_add_resources(MihomoPlugin "mh_icons"
    PREFIX "/mh"
    BASE "assets"
    FILES assets/icon.png
)

qt_add_resources(MihomoPlugin "mh_qml"
    PREFIX "/mh"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}"
    FILES
        qml/UiControls.qml
        qml/MainWindow.qml
        qml/DashboardView.qml
        qml/ProxiesView.qml
        qml/ProfilesView.qml
        qml/AutoBypassView.qml
        qml/ConnectionsView.qml
        qml/SettingsView.qml
)

option(BUILD_TESTS "Build unit tests" ON)
if(BUILD_TESTS)
    qt_add_executable(mihomo_tests
        tests/CoreTests.cpp
    )
    target_include_directories(mihomo_tests PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/src")
    target_link_libraries(mihomo_tests PRIVATE
        mihomo_core
        Qt6::Core
        Qt6::Gui
    )
    if(MSVC)
        set_target_properties(mihomo_tests PROPERTIES
            MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>DLL"
        )
    endif()
endif()
