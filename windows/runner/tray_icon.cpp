#include "tray_icon.h"

#include <cwchar>

#include "resource.h"

namespace {

constexpr UINT kTrayIconId = 1;
constexpr int kTooltipBuffer = 128;

}  // namespace

TrayIcon::~TrayIcon() {
  Remove();
}

bool TrayIcon::Add(HWND window, UINT callback_message) {
  if (added_) {
    return true;
  }
  if (window == nullptr) {
    return false;
  }

  data_ = {};
  data_.cbSize = static_cast<DWORD>(sizeof(NOTIFYICONDATAW));
  data_.hWnd = window;
  data_.uID = kTrayIconId;
  data_.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  data_.uCallbackMessage = callback_message;
  data_.hIcon = LoadIconW(GetModuleHandleW(nullptr),
                          MAKEINTRESOURCEW(IDI_APP_ICON));
  if (data_.hIcon == nullptr) {
    data_.hIcon = LoadIconW(nullptr, IDI_APPLICATION);
  }
  lstrcpynW(data_.szTip, L"中育Toolbox · MCP", kTooltipBuffer);

  added_ = Shell_NotifyIconW(NIM_ADD, &data_) != FALSE;
  if (added_) {
    // 使用新版回调格式，右键菜单和左右键点击行为更稳定。
    data_.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &data_);
  }
  return added_;
}

void TrayIcon::Remove() {
  if (!added_) {
    return;
  }
  Shell_NotifyIconW(NIM_DELETE, &data_);
  added_ = false;
}

bool TrayIcon::Refresh(HWND window, UINT callback_message) {
  Remove();
  return Add(window, callback_message);
}

bool TrayIcon::ShowBalloon(const wchar_t* title, const wchar_t* text) {
  if (!added_) {
    return false;
  }
  data_.uFlags = NIF_INFO;
  lstrcpynW(data_.szInfoTitle, title == nullptr ? L"" : title, 64);
  lstrcpynW(data_.szInfo, text == nullptr ? L"" : text, 256);
  data_.dwInfoFlags = NIIF_INFO;
  const bool shown = Shell_NotifyIconW(NIM_MODIFY, &data_) != FALSE;
  data_.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  return shown;
}
