#include "common.h"

#include <windows.h>

#include <share.h>

#include <climits>
#include <cstdarg>
#include <cstdio>
#include <cwchar>

#include "layout.h"

namespace cbvr {

namespace {

FILE* g_log = nullptr;

bool ReadInt(const wchar_t* text, long long min, long long max, long long* out) {
  wchar_t* end = nullptr;
  const long long value = std::wcstoll(text, &end, 10);
  if (end == text || *end != L'\0' || value < min || value > max) return false;
  *out = value;
  return true;
}

}  // namespace

std::string Utf8(const std::wstring& text) {
  if (text.empty()) return {};
  const int size = WideCharToMultiByte(CP_UTF8, 0, text.c_str(),
                                       static_cast<int>(text.size()), nullptr,
                                       0, nullptr, nullptr);
  std::string out(static_cast<size_t>(size), '\0');
  WideCharToMultiByte(CP_UTF8, 0, text.c_str(), static_cast<int>(text.size()),
                      out.data(), size, nullptr, nullptr);
  return out;
}

std::wstring Wide(const std::string& text) {
  if (text.empty()) return {};
  const int size = MultiByteToWideChar(CP_UTF8, 0, text.c_str(),
                                       static_cast<int>(text.size()), nullptr, 0);
  std::wstring out(static_cast<size_t>(size), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.c_str(), static_cast<int>(text.size()),
                      out.data(), size);
  return out;
}

bool ParseOptions(int argc, wchar_t** argv, Options* out) {
  for (int i = 1; i < argc; i++) {
    const std::wstring name = argv[i];
    if (i + 1 >= argc) {
      Log("missing value for %s", Utf8(name).c_str());
      return false;
    }
    const wchar_t* value = argv[++i];
    long long number = 0;
    if (name == L"--source") {
      out->source = value;
    } else if (name == L"--projection") {
      if (!ReadInt(value, kFlat, kEquirect360, &number)) return false;
      out->projection = static_cast<int>(number);
    } else if (name == L"--stereo") {
      if (!ReadInt(value, kMono, kTopBottom, &number)) return false;
      out->stereo = static_cast<int>(number);
    } else if (name == L"--position-ms") {
      if (!ReadInt(value, 0, 1LL << 40, &number)) return false;
      out->position_ms = number;
    } else if (name == L"--playback") {
      if (!out->playback.Parse(Utf8(value))) return false;
    } else if (name == L"--detect-stereo") {
      if (!ReadInt(value, 0, 1, &number)) return false;
      out->detect_stereo = number != 0;
    } else if (name == L"--wait-seconds") {
      if (!ReadInt(value, 0, 3600, &number)) return false;
      out->wait_seconds = static_cast<int>(number);
    } else if (name == L"--probe-video") {
      if (!ReadInt(value, 1, 600, &number)) return false;
      out->probe_seconds = static_cast<int>(number);
    } else if (name == L"--probe-max-image") {
      if (!ReadInt(value, 256, 16384, &number)) return false;
      out->probe_max_image = static_cast<int>(number);
    } else if (name == L"--probe-scene") {
      if (!ReadInt(value, 0, kEnvCount - 1, &number)) return false;
      out->probe_scene = static_cast<int>(number);
    } else if (name == L"--scene-shader") {
      out->scene_shader = value;
    } else if (name == L"--probe-beam") {
      if (!ReadInt(value, 0, 1, &number)) return false;
      out->probe_beam = number != 0;
    } else if (name == L"--probe-menu") {
      if (!ReadInt(value, 0, 1, &number)) return false;
      out->probe_menu = number != 0;
    } else if (name == L"--menu-labels") {
      out->menu_labels = value;
    } else if (name == L"--environment") {
      if (!ReadInt(value, 0, kEnvCount - 1, &number)) return false;
      out->environment = static_cast<int>(number);
    } else if (name == L"--window") {
      if (!ReadInt(value, 1, LLONG_MAX, &number)) return false;
      out->window = number;
    } else if (name == L"--bridge") {
      if (!ReadInt(value, 1, 65535, &number)) return false;
      out->bridge_port = static_cast<int>(number);
    } else if (name == L"--token") {
      out->token = value;
    } else if (name == L"--title") {
      out->title = value;
    } else if (name == L"--text-waiting") {
      out->text_waiting = value;
    } else if (name == L"--text-playing") {
      out->text_playing = value;
    } else if (name == L"--log") {
      out->log_path = value;
    } else {
      Log("unknown option %s", Utf8(name).c_str());
      return false;
    }
  }
  if (out->probe_scene >= 0 || out->probe_menu) return true;
  // Panel mode has no source until the app sends one. It needs the bridge,
  // except for the capture self-test.
  if (out->window != 0) {
    return out->probe_seconds > 0 || (out->bridge_port != 0 && !out->token.empty());
  }
  return !out->source.empty();
}

void OpenLog(const std::wstring& path) {
  if (g_log != nullptr || path.empty()) return;
  // Keep the previous run's log, and keep this one readable while it runs.
  MoveFileExW(path.c_str(), (path + L".prev").c_str(), MOVEFILE_REPLACE_EXISTING);
  g_log = _wfsopen(path.c_str(), L"w", _SH_DENYWR);
}

void Log(const char* format, ...) {
  SYSTEMTIME now;
  GetLocalTime(&now);
  char line[4096];
  va_list args;
  va_start(args, format);
  vsnprintf(line, sizeof(line), format, args);
  va_end(args);
  char stamped[4200];
  snprintf(stamped, sizeof(stamped), "%02d:%02d:%02d.%03d %s\n", now.wHour,
           now.wMinute, now.wSecond, now.wMilliseconds, line);
  OutputDebugStringA(stamped);
  if (g_log != nullptr) {
    fputs(stamped, g_log);
    fflush(g_log);
  }
}

}  // namespace cbvr
