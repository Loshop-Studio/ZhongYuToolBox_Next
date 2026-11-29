#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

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
  void ExitFromTray();

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  TrayIcon tray_icon_;
  UINT taskbar_created_message_ = 0;
  bool tray_available_ = false;
  bool exit_allowed_ = false;
  bool tray_hint_shown_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
