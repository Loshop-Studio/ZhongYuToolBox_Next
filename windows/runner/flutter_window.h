#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "tray_icon.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  static constexpr UINT kTrayCallbackMessage = WM_APP + 100;
  static constexpr UINT kTrayShowCommand = 1001;
  static constexpr UINT kTrayExitCommand = 1002;

  void ShowFromTray();
  void ShowTrayMenu(HWND window);

  // 退出统一走这里：先让 Dart 侧收尾，再硬退出进程。
  // 不能走 DestroyWindow -> 引擎析构的优雅路径，原因见 flutter_window.cpp。
  void RequestExit();

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // 与 Dart 侧 AppExitCoordinator 通信的通道（zhongyu_toolbox/app）。
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> app_channel_;

  // 与 Dart 侧 WebView 初始化通信的 COM 兜底通道（zhongyu_toolbox/com）。
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> com_channel_;

  TrayIcon tray_icon_;
  UINT taskbar_created_message_ = 0;
  bool tray_available_ = false;
  bool exit_requested_ = false;
  bool tray_hint_shown_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
