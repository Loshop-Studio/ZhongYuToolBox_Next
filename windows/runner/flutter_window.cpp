#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  tray_available_ = tray_icon_.Add(GetHandle(), kTrayCallbackMessage);
  taskbar_created_message_ = RegisterWindowMessageW(L"TaskbarCreated");

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  tray_icon_.Remove();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::ShowFromTray() {
  HWND window = GetHandle();
  if (window == nullptr) {
    return;
  }
  ShowWindow(window, SW_RESTORE);
  ShowWindow(window, SW_SHOW);
  SetForegroundWindow(window);
}

void FlutterWindow::ExitFromTray() {
  exit_allowed_ = true;
  tray_icon_.Remove();
  HWND window = GetHandle();
  if (window != nullptr) {
    PostMessageW(window, WM_CLOSE, 0, 0);
  }
}

void FlutterWindow::ShowTrayMenu(HWND window) {
  HMENU menu = CreatePopupMenu();
  if (menu == nullptr) {
    return;
  }
  AppendMenuW(menu, MF_STRING, kTrayShowCommand, L"显示主窗口");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kTrayExitCommand, L"退出中育Toolbox");

  POINT cursor{};
  GetCursorPos(&cursor);
  // TrackPopupMenu 需要窗口在前台，否则点击菜单外部无法关闭。
  SetForegroundWindow(window);
  const UINT command = static_cast<UINT>(TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY, cursor.x,
      cursor.y, 0, window, nullptr));
  DestroyMenu(menu);
  PostMessageW(window, WM_NULL, 0, 0);

  if (command == kTrayShowCommand) {
    ShowFromTray();
  } else if (command == kTrayExitCommand) {
    ExitFromTray();
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Explorer 重启后托盘图标会消失，重新添加。
  if (taskbar_created_message_ != 0 && message == taskbar_created_message_) {
    tray_available_ = tray_icon_.Refresh(hwnd, kTrayCallbackMessage);
    return 0;
  }

  if (message == WM_CLOSE) {
    if (!exit_allowed_ && !tray_available_) {
      // 托盘图标创建失败时不能隐藏窗口，否则用户无法再找回。
      exit_allowed_ = true;
      tray_icon_.Remove();
      DestroyWindow(hwnd);
      return 0;
    }
    if (!exit_allowed_) {
      // 关闭窗口默认不退出：隐藏到托盘，MCP / 下载 / 登录态继续工作。
      ShowWindow(hwnd, SW_HIDE);
      if (!tray_hint_shown_) {
        tray_hint_shown_ = true;
        tray_icon_.ShowBalloon(
            L"中育Toolbox 仍在后台运行",
            L"双击托盘图标可恢复窗口；右键托盘图标可退出程序。");
      }
      return 0;
    }
    tray_icon_.Remove();
    DestroyWindow(hwnd);
    return 0;
  }

  if (message == kTrayCallbackMessage) {
    const UINT event = LOWORD(lparam);
    if (event == WM_LBUTTONUP || event == WM_LBUTTONDBLCLK) {
      ShowFromTray();
      return 0;
    }
    if (event == WM_RBUTTONUP || event == WM_CONTEXTMENU) {
      ShowTrayMenu(hwnd);
      return 0;
    }
    return 0;
  }

  if (message == WM_QUERYENDSESSION) {
    return TRUE;
  }
  if (message == WM_ENDSESSION) {
    if (wparam != 0) {
      exit_allowed_ = true;
      tray_icon_.Remove();
      PostMessageW(hwnd, WM_CLOSE, 0, 0);
    }
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
