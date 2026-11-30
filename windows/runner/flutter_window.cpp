#include "flutter_window.h"

#include <flutter_windows.h>

#include <algorithm>
#include <cmath>
#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr const wchar_t kWindowBoundsRegKey[] = L"Software\\Mewsic\\Window";
constexpr unsigned int kMinWindowWidth = 420;
constexpr unsigned int kMinWindowHeight = 520;

bool ReadDword(HKEY key, const wchar_t* name, DWORD* out) {
  DWORD type = 0;
  DWORD size = sizeof(DWORD);
  return ::RegQueryValueExW(key, name, nullptr, &type,
                            reinterpret_cast<LPBYTE>(out), &size) ==
             ERROR_SUCCESS &&
         type == REG_DWORD;
}

void WriteDword(HKEY key, const wchar_t* name, DWORD value) {
  ::RegSetValueExW(key, name, 0, REG_DWORD,
                   reinterpret_cast<const BYTE*>(&value), sizeof(value));
}

}  // namespace

std::optional<FlutterWindow::SavedBounds> FlutterWindow::LoadSavedBounds() {
  HKEY key = nullptr;
  if (::RegOpenKeyExW(HKEY_CURRENT_USER, kWindowBoundsRegKey, 0, KEY_READ,
                      &key) != ERROR_SUCCESS) {
    return std::nullopt;
  }

  DWORD width = 0;
  DWORD height = 0;
  DWORD x = 0;
  DWORD y = 0;
  DWORD maximized = 0;
  const bool has_size =
      ReadDword(key, L"Width", &width) && ReadDword(key, L"Height", &height);
  const bool has_pos =
      ReadDword(key, L"X", &x) && ReadDword(key, L"Y", &y);
  ReadDword(key, L"Maximized", &maximized);
  ::RegCloseKey(key);

  if (!has_size || width < kMinWindowWidth || height < kMinWindowHeight) {
    return std::nullopt;
  }

  SavedBounds bounds;
  bounds.width = static_cast<unsigned int>(width);
  bounds.height = static_cast<unsigned int>(height);
  bounds.x = static_cast<int>(x);
  bounds.y = static_cast<int>(y);
  bounds.has_position = has_pos;
  bounds.maximized = maximized != 0;
  return bounds;
}

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

void FlutterWindow::ApplySavedBounds(const SavedBounds& bounds) {
  initial_bounds_ = bounds;
  if (bounds.maximized && show_command_ == SW_SHOWNORMAL) {
    show_command_ = SW_SHOWMAXIMIZED;
  }
}

void FlutterWindow::StartWithLink(const std::string& link) {
  if (link.empty()) return;
  if (!mewsic::WantsForeground(link)) show_command_ = SW_SHOWMINNOACTIVE;
  link_router_.Open(link);
}

void FlutterWindow::SaveBounds(HWND hwnd) const {
  if (hwnd == nullptr) return;
  WINDOWPLACEMENT wp{};
  wp.length = sizeof(WINDOWPLACEMENT);
  if (!::GetWindowPlacement(hwnd, &wp)) return;

  const RECT& normal = wp.rcNormalPosition;
  const int phys_width = normal.right - normal.left;
  const int phys_height = normal.bottom - normal.top;
  if (phys_width <= 0 || phys_height <= 0) return;

  HMONITOR monitor = ::MonitorFromRect(&normal, MONITOR_DEFAULTTONEAREST);
  const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  const double scale = dpi > 0 ? dpi / 96.0 : 1.0;

  const unsigned int logical_width =
      std::max(kMinWindowWidth,
               static_cast<unsigned int>(std::lround(phys_width / scale)));
  const unsigned int logical_height =
      std::max(kMinWindowHeight,
               static_cast<unsigned int>(std::lround(phys_height / scale)));

  HKEY key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, kWindowBoundsRegKey, 0, nullptr, 0,
                        KEY_WRITE, nullptr, &key, nullptr) != ERROR_SUCCESS) {
    return;
  }
  WriteDword(key, L"Width", static_cast<DWORD>(logical_width));
  WriteDword(key, L"Height", static_cast<DWORD>(logical_height));
  WriteDword(key, L"X", static_cast<DWORD>(normal.left));
  WriteDword(key, L"Y", static_cast<DWORD>(normal.top));
  WriteDword(key, L"Maximized", wp.showCmd == SW_SHOWMAXIMIZED ? 1 : 0);
  ::RegCloseKey(key);
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  if (initial_bounds_.has_value() && initial_bounds_->has_position) {
    // The position was saved from rcNormalPosition, which is in workspace
    // coordinates (offset by a taskbar on the top or left), so it goes back
    // through SetWindowPlacement, which reads the same coordinates. Moving
    // it with SetWindowPos (screen coordinates) would shift the window by
    // the taskbar's width on every launch.
    HWND hwnd = GetHandle();
    WINDOWPLACEMENT wp{};
    wp.length = sizeof(WINDOWPLACEMENT);
    if (hwnd != nullptr && ::GetWindowPlacement(hwnd, &wp)) {
      const LONG w = wp.rcNormalPosition.right - wp.rcNormalPosition.left;
      const LONG h = wp.rcNormalPosition.bottom - wp.rcNormalPosition.top;
      RECT target{initial_bounds_->x, initial_bounds_->y,
                  initial_bounds_->x + w, initial_bounds_->y + h};
      // Only restore the saved position if it lands on a connected monitor.
      if (::MonitorFromRect(&target, MONITOR_DEFAULTTONULL) != nullptr) {
        wp.rcNormalPosition = target;
        wp.flags = 0;
        // Still hidden: the first frame shows it with show_command_.
        wp.showCmd = SW_HIDE;
        ::SetWindowPlacement(hwnd, &wp);
      }
    }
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
  link_router_.Attach(flutter_controller_->engine()->messenger());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    ::ShowWindow(this->GetHandle(), show_command_);
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // A second launch handing over its mewsic:// link (see link_router.h).
  if (message == WM_COPYDATA) {
    const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (data != nullptr && data->dwData == mewsic::kLinkMagic) {
      const std::string link(static_cast<const char*>(data->lpData),
                             data->cbData);
      if (mewsic::WantsForeground(link)) mewsic::RaiseWindow(hwnd);
      if (!link.empty()) link_router_.Open(link);
      return TRUE;
    }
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
    case WM_CLOSE:
      SaveBounds(hwnd);
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
