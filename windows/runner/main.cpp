#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "link_router.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  // One Mewsic at a time: a second launch (a mewsic:// link from Raycast, or
  // a plain double-click) hands over to the one that is running and exits.
  const std::string link = mewsic::FindLink(command_line_arguments);
  if (mewsic::ForwardToRunningInstance(link)) {
    ::CoUninitialize();
    return EXIT_SUCCESS;
  }
  mewsic::RegisterUrlProtocol();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  window.StartWithLink(link);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1320, 840);
  if (const auto saved = FlutterWindow::LoadSavedBounds()) {
    size = Win32Window::Size(saved->width, saved->height);
    window.ApplySavedBounds(*saved);
  }
  if (!window.Create(L"Mewsic", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
