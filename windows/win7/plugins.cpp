#include "flutter/generated_plugin_registrant.h"
#include <windows.h>
#include <fstream>
#include <string>

void RegisterPlugins(flutter::PluginRegistry* registry) {
  wchar_t exe[32768];
  DWORD length = GetModuleFileNameW(nullptr, exe, 32768);
  if (!length || length == 32768) return;
  std::wstring base(exe, length);
  base.resize(base.find_last_of(L"\\/") + 1);
  struct Plugin { const wchar_t* dll; const char* registrar; };
  static const Plugin plugins[] = {
    {L"dynamic_color_plugin.dll", "DynamicColorPluginCApi"},
    {L"file_selector_windows_plugin.dll", "FileSelectorWindows"},
    {L"flutter_inappwebview_windows_plugin.dll", "FlutterInappwebviewWindowsPluginCApi"},
    {L"media_kit_libs_windows_video_plugin.dll", "MediaKitLibsWindowsVideoPluginCApi"},
    {L"media_kit_video_plugin.dll", "MediaKitVideoPluginCApi"},
    {L"objectbox_flutter_libs_plugin.dll", "ObjectboxFlutterLibsPlugin"},
    {L"pdfx_plugin.dll", "PdfxPlugin"},
    {L"record_windows_plugin.dll", "RecordWindowsPluginCApi"},
    {L"url_launcher_windows_plugin.dll", "UrlLauncherWindows"}
  };
  for (const auto& plugin : plugins) {
    auto module = LoadLibraryExW((base + plugin.dll).c_str(), nullptr, LOAD_WITH_ALTERED_SEARCH_PATH);
    auto symbol = std::string(plugin.registrar) + "RegisterWithRegistrar";
    using Init = void (*)(FlutterDesktopPluginRegistrarRef);
    auto init = module ? reinterpret_cast<Init>(GetProcAddress(module, symbol.c_str())) : nullptr;
    if (init) {
      init(registry->GetRegistrarForPlugin(plugin.registrar));
    } else {
      OutputDebugStringW((std::wstring(L"Next Win7: plugin unavailable: ") + plugin.dll).c_str());
      if (module) FreeLibrary(module);
    }
  }
}
