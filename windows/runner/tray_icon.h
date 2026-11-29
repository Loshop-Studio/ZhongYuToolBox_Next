#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <windows.h>
#include <shellapi.h>

#include <string>

// Windows 任务栏托盘图标。只负责图标的创建/删除/气泡提示，
// 菜单和点击行为由 FlutterWindow 处理，避免把窗口逻辑塞进这里。
class TrayIcon {
 public:
  TrayIcon() = default;
  ~TrayIcon();

  TrayIcon(const TrayIcon&) = delete;
  TrayIcon& operator=(const TrayIcon&) = delete;

  bool Add(HWND window, UINT callback_message);
  void Remove();
  bool Refresh(HWND window, UINT callback_message);

  bool ShowBalloon(const wchar_t* title, const wchar_t* text);

 private:
  NOTIFYICONDATAW data_{};
  bool added_ = false;
};

#endif  // RUNNER_TRAY_ICON_H_
