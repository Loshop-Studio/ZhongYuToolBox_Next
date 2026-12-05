# ObjectBox native SDK (vendored so Windows builds do not download from GitHub).
set(
  FETCHCONTENT_SOURCE_DIR_OBJECTBOX-DOWNLOAD
  "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/objectbox"
  CACHE PATH "Local ObjectBox SDK"
)

# Project-level configuration.
cmake_minimum_required(VERSION 3.14)
project(zhongyu_toolbox LANGUAGES CXX)

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "zhongyu_toolbox")

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(VERSION 3.14...3.25)

# Define build configuration option.
get_property(IS_MULTICONFIG GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
if(IS_MULTICONFIG)
  set(CMAKE_CONFIGURATION_TYPES "Debug;Profile;Release"
    CACHE STRING "" FORCE)
else()
  if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE "Debug" CACHE
      STRING "Flutter build mode" FORCE)
    set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
      "Debug" "Profile" "Release")
  endif()
endif()
# Define settings for the Profile build mode.
set(CMAKE_EXE_LINKER_FLAGS_PROFILE "${CMAKE_EXE_LINKER_FLAGS_RELEASE}")
set(CMAKE_SHARED_LINKER_FLAGS_PROFILE "${CMAKE_SHARED_LINKER_FLAGS_RELEASE}")
set(CMAKE_C_FLAGS_PROFILE "${CMAKE_C_FLAGS_RELEASE}")
set(CMAKE_CXX_FLAGS_PROFILE "${CMAKE_CXX_FLAGS_RELEASE}")

# Use Unicode for all projects.
add_definitions(-DUNICODE -D_UNICODE)

# Compilation settings that should be applied to most targets.
#
# Be cautious about adding new options here, as plugins use this function by
# default. In most cases, you should add new options to specific targets instead
# of modifying this function.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_17)
  target_compile_options(${TARGET} PRIVATE /W4 /WX /wd"4100")
  target_compile_options(${TARGET} PRIVATE /EHsc)
  target_compile_definitions(${TARGET} PRIVATE "_HAS_EXCEPTIONS=0")
  target_compile_definitions(${TARGET} PRIVATE "$<$<CONFIG:Debug>:_DEBUG>")
endfunction()

# Flutter library and tool build rules.
set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/flutter")
add_subdirectory(${FLUTTER_MANAGED_DIR})

# Application build; see runner/CMakeLists.txt.
add_subdirectory("runner")


# Generated plugin build rules, which manage building the plugins and adding
# them to the application.
include(flutter/generated_plugins.cmake)

# The plugin's C++/WinRT headers still use experimental coroutines on MSVC.
if(MSVC AND TARGET flutter_inappwebview_windows_plugin)
  target_compile_definitions(flutter_inappwebview_windows_plugin PRIVATE
    _SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS)
  # The plugin compiles many sources in parallel into one program database.
  # Serialize PDB writes to avoid MSVC C1041 failures in Debug builds.
  target_compile_options(flutter_inappwebview_windows_plugin PRIVATE /FS)
endif()


# === Installation ===
# Support files are copied into place next to the executable, so that it can
# run in place. This is done instead of making a separate bundle (as on Linux)
# so that building and running from within Visual Studio will work.
set(BUILD_BUNDLE_DIR "$<TARGET_FILE_DIR:${BINARY_NAME}>")
# Make the "install" step default, as it's required to run.
set(CMAKE_VS_INCLUDE_INSTALL_TO_DEFAULT_BUILD 1)
# Keep every configuration self-contained beside its executable. Recent CMake
# versions may initialize the cache to Program Files before the template's
# default-prefix check runs, which breaks non-admin Debug builds.
set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)

set(INSTALL_BUNDLE_DATA_DIR "${CMAKE_INSTALL_PREFIX}/data")
set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_ICU_DATA_FILE}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

if(PLUGIN_BUNDLED_LIBRARIES)
  install(FILES "${PLUGIN_BUNDLED_LIBRARIES}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endif()

# Copy the native assets provided by the build.dart from all packages.
set(NATIVE_ASSETS_DIR "${PROJECT_BUILD_DIR}native_assets/windows/")
install(DIRECTORY "${NATIVE_ASSETS_DIR}"
   DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
   COMPONENT Runtime)

# JS 插件运行时：把 windows/runner/runtime/node 复制到可执行文件旁的 runtime/。
# 目录不存在时跳过，开发期仍可用 PATH 里的 node。
set(JS_PLUGIN_RUNTIME_DIR "${CMAKE_CURRENT_SOURCE_DIR}/runner/runtime")
if(EXISTS "${JS_PLUGIN_RUNTIME_DIR}")
  install(DIRECTORY "${JS_PLUGIN_RUNTIME_DIR}/"
    DESTINATION "${CMAKE_INSTALL_PREFIX}/runtime"
    COMPONENT Runtime)
endif()

# Fully re-copy the assets directory on each build to avoid having stale files
# from a previous install.
set(FLUTTER_ASSET_DIR_NAME "flutter_assets")
install(CODE "
  file(REMOVE_RECURSE \"${INSTALL_BUNDLE_DATA_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  " COMPONENT Runtime)
install(DIRECTORY "${PROJECT_BUILD_DIR}/${FLUTTER_ASSET_DIR_NAME}"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)

# Install the AOT library on non-Debug builds only.
install(FILES "${AOT_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  CONFIGURATIONS Profile;Release
  COMPONENT Runtime)

# === MSVC C++ 运行库（app-local 部署）===
# Windows 不自带 vcruntime140*.dll / msvcp140*.dll：目标机器没装过
# 「Microsoft Visual C++ 2015-2022 可再发行组件包」时，双击 exe 会直接报
# 「找不到 vcruntime140_1.dll」（本工程 exe 和多个插件 DLL 都导入它）。
# 把 VS 自带的整套 CRT 拷到 exe 旁边，是微软官方支持的 app-local 部署方式：
# 安装包/zip 自包含，目标机器不需要再装任何东西。
if(MSVC)
  # 需要时可以在 cmake 命令行用 -DMSVC_CRT_DIR=<...\Microsoft.VC143.CRT> 覆盖。
  set(MSVC_CRT_DIR "" CACHE PATH
    "MSVC CRT DLL 目录（留空则按编译器路径自动探测）")
  if(NOT MSVC_CRT_DIR)
    # cl.exe 在 <VC>/Tools/MSVC/<ver>/bin/Hostx64/x64/，Redist 在同级 VC 目录下。
    get_filename_component(_zytb_cl_dir "${CMAKE_CXX_COMPILER}" DIRECTORY)
    get_filename_component(_zytb_msvc_root "${_zytb_cl_dir}/../../.." ABSOLUTE)
    get_filename_component(_zytb_vc_root "${_zytb_msvc_root}/../../.." ABSOLUTE)
    file(GLOB _zytb_crt_candidates
      "${_zytb_vc_root}/Redist/MSVC/*/x64/Microsoft.VC*.CRT")
    if(NOT _zytb_crt_candidates)
      # 兜底：CMAKE_CXX_COMPILER 不是完整路径时，按 VS 常见安装目录再找一遍。
      # 注意不要写 $ENV{ProgramFiles(x86)}：在 CMP0053 新策略下括号是语法错误，
      # 这里用 Program Files 的兄弟目录推算。
      set(_zytb_pf "$ENV{ProgramFiles}")
      if(_zytb_pf)
        file(GLOB _zytb_crt_candidates
          "${_zytb_pf}/Microsoft Visual Studio/*/*/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT"
          "${_zytb_pf} (x86)/Microsoft Visual Studio/*/*/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT")
      endif()
    endif()
    if(_zytb_crt_candidates)
      # 同一套 VS 里多个 CRT 版本时取最大的（路径前缀相同，字典序即版本序）。
      list(SORT _zytb_crt_candidates)
      list(LENGTH _zytb_crt_candidates _zytb_crt_count)
      math(EXPR _zytb_crt_last "${_zytb_crt_count} - 1")
      list(GET _zytb_crt_candidates ${_zytb_crt_last} MSVC_CRT_DIR)
    else()
      # 只装了编译器组件、没装 Redist 组件：cl.exe 同目录也有发行版 DLL（少
      # concrt140/vccorlib140，本工程用不到）。
      message(STATUS "MSVC Redist 目录不存在，改用编译器目录: ${_zytb_cl_dir}")
      set(MSVC_CRT_DIR "${_zytb_cl_dir}")
    endif()
  endif()

  file(GLOB MSVC_CRT_FILES
    "${MSVC_CRT_DIR}/msvcp140*.dll"
    "${MSVC_CRT_DIR}/vcruntime140*.dll"
    "${MSVC_CRT_DIR}/concrt140.dll"
    "${MSVC_CRT_DIR}/vccorlib140.dll")

  if(MSVC_CRT_FILES)
    install(FILES ${MSVC_CRT_FILES}
      DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
      CONFIGURATIONS Profile;Release
      COMPONENT Runtime)
    list(LENGTH MSVC_CRT_FILES _zytb_crt_files_count)
    message(STATUS
      "Bundling ${_zytb_crt_files_count} MSVC runtime DLL(s) from ${MSVC_CRT_DIR}")
  else()
    # Release 产物少了运行库在「干净」的机器上必然启动失败，这里必须让人看到。
    message(WARNING
      "没有找到 MSVC 运行库 DLL（${MSVC_CRT_DIR}）。产物在没装 VC++ "
      "2015-2022 可再发行包的机器上会报「缺少 vcruntime140_1.dll」。"
      "请安装 VS 的「C++ 2015-2022 可再发行组件」或传 -DMSVC_CRT_DIR=...")
  endif()
endif()
