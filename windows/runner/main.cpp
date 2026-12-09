#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <string>

#include "flutter_window.h"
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

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  // plan_online_migration.md §0.3 — the window's native title bar is set
  // HERE, natively, independent of MaterialApp.title (the standard
  // Flutter Windows embedder does not read MaterialApp.title for the
  // Win32 window caption at all). --dart-define values are baked into the
  // Dart AOT snapshot and are not otherwise readable from this native
  // entry point, so this reads a plain OS environment variable instead —
  // set it ALONGSIDE the --dart-define when launching against staging, so
  // both the actual Supabase target (controlled by the dart-define) and
  // this title-bar indicator (controlled by this env var) agree. See
  // finished_online_migration.md's entry for this phase for the exact
  // combined launch commands.
  std::wstring window_title = L"eldaleel_admin";
  wchar_t env_buffer[32] = {0};
  DWORD env_len =
      ::GetEnvironmentVariableW(L"SUPABASE_ENV", env_buffer, 32);
  if (env_len > 0 && env_len < 32) {
    std::wstring env_value(env_buffer);
    if (env_value == L"staging" || env_value == L"STAGING" ||
        env_value == L"Staging") {
      window_title = L"eldaleel_admin [STAGING]";
    }
  }

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(window_title, origin, size)) {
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
