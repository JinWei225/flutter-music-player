#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>
#include <optional>
#include <string>

#include "link_router.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  struct SavedBounds {
    unsigned int width;
    unsigned int height;
    int x = 0;
    int y = 0;
    bool has_position = false;
    bool maximized = false;
  };

  // Loads the previously saved window size/position from the registry, if any.
  static std::optional<SavedBounds> LoadSavedBounds();

  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

  // Restores the saved position / maximized state once the window is created.
  void ApplySavedBounds(const SavedBounds& bounds);

  // The `mewsic://` link this launch was started with, if any. A link that
  // only plays something starts the window minimised and inactive, so
  // Raycast does not pull the app in front of whatever you were doing.
  void StartWithLink(const std::string& link);

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void SaveBounds(HWND hwnd) const;

  // The project to run.
  flutter::DartProject project_;

  mewsic::LinkRouter link_router_;

  // How the window first appears (a ShowWindow command).
  int show_command_ = SW_SHOWNORMAL;

  // Saved bounds to apply when creating / showing the window.
  std::optional<SavedBounds> initial_bounds_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
