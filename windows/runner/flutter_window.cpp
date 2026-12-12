#include "flutter_window.h"

#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>

#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <optional>
#include <thread>
#include <variant>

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

  // Dart 侧 AppExitCoordinator 通过这个通道接收退出请求，并回报收尾完成。
  app_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "zhongyu_toolbox/app",
      &flutter::StandardMethodCodec::GetInstance());
  app_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "exit") {
          result->Success();
          RequestExit();
          return;
        }
        if (call.method_name() == "setDarkMode") {
          // Flutter 侧主题切换后调用，让标题栏跟着 App 的亮暗走。
          bool dark = false;
          if (const auto* value = std::get_if<bool>(call.arguments())) {
            dark = *value;
          }
          Win32Window::SetAppDarkMode(GetHandle(), dark);
          result->Success();
          return;
        }
        result->NotImplemented();
      });

  tray_available_ = tray_icon_.Add(GetHandle(), kTrayCallbackMessage);
  taskbar_created_message_ = RegisterWindowMessageW(L"TaskbarCreated");

  // Dart 侧在创建 WebView2 环境前会调用这里，确保当前平台线程已初始化 COM。
  // 热重启或个别插件影响下平台线程的 COM 可能被反初始化，WebView2 会报
  // CO_E_NOTINITIALIZED（-2147221008），导致整个 WebView 不可用。
  com_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "zhongyu_toolbox/com",
      &flutter::StandardMethodCodec::GetInstance());
  com_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
             result) {
        if (call.method_name() == "ensureInitialized") {
          HRESULT hr = ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
          if (SUCCEEDED(hr) || hr == RPC_E_CHANGED_MODE) {
            result->Success();
          } else {
            result->Error("com_init_failed", "CoInitializeEx failed");
          }
          return;
        }
        result->NotImplemented();
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
    if (std::getenv("ZYTB_WIN7_SMOKE")) {
      std::fputs("Next first frame rendered\n", stderr);
      std::fflush(stderr);
    }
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

void FlutterWindow::RequestExit() {
  if (exit_requested_) {
    return;
  }
  exit_requested_ = true;
  tray_available_ = false;
  tray_icon_.Remove();

  // 兜底：Dart 侧迟迟不回复（或引擎已经半死）时，2 秒后无条件结束进程。
  // 退出路径上故意不调用 DestroyWindow，也不析构 FlutterViewController：
  // 在部分显卡驱动上销毁 ANGLE/D3D11 设备会进入死循环（实测
  // igd10um64xe.dll 里单线程 100% CPU 空转），进程对象回收不掉，
  // 任务管理器里就会一直挂着“中育Toolbox”。
  std::thread([] {
    std::this_thread::sleep_for(std::chrono::milliseconds(2000));
    ::TerminateProcess(::GetCurrentProcess(), 0);
  }).detach();

  if (app_channel_ == nullptr) {
    ::TerminateProcess(::GetCurrentProcess(), 0);
    return;
  }
  // 不管 Dart 侧是成功、报错还是没注册处理器，最后都硬退出。
  app_channel_->InvokeMethod(
      "exitRequested", nullptr,
      std::make_unique<flutter::MethodResultFunctions<flutter::EncodableValue>>(
          [](const flutter::EncodableValue*) {
            ::TerminateProcess(::GetCurrentProcess(), 0);
          },
          [](const std::string&, const std::string&,
             const flutter::EncodableValue*) {
            ::TerminateProcess(::GetCurrentProcess(), 0);
          },
          [] { ::TerminateProcess(::GetCurrentProcess(), 0); }));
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
    RequestExit();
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
    // 退出流程已经在进行（托盘退出 / 系统关机），忽略重复的关闭请求。
    if (exit_requested_) {
      return 0;
    }
    if (!tray_available_) {
      // 托盘图标创建失败时不能隐藏窗口，否则用户无法再找回。
      RequestExit();
      return 0;
    }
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
      RequestExit();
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
