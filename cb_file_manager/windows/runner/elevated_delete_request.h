#ifndef ELEVATED_DELETE_REQUEST_H_
#define ELEVATED_DELETE_REQUEST_H_

#include <optional>
#include <string>
#include <vector>

namespace elevated_delete {

inline constexpr wchar_t kFlag[] = L"--delete-items-elevated";
inline constexpr size_t kMaxParameterChars = 24000;

inline bool IsSlash(wchar_t c) { return c == L'\\' || c == L'/'; }

inline bool IsDrivePath(const std::wstring& path) {
  return path.size() >= 3 &&
         ((path[0] >= L'A' && path[0] <= L'Z') ||
          (path[0] >= L'a' && path[0] <= L'z')) &&
         path[1] == L':' && IsSlash(path[2]);
}

inline bool IsUncTail(const std::wstring& path) {
  const auto slash = path.find_first_of(L"\\/");
  if (slash == std::wstring::npos || slash == 0 ||
      slash + 1 >= path.size()) return false;
  const auto server = path.substr(0, slash);
  return server != L"." && server != L"?" && !IsSlash(path[slash + 1]);
}

// Only filesystem paths, never another flag, a relative location, or Shell
// namespace/device syntax. Preserve the exact approved path (no wildcard or
// shell expansion). Ordinary and extended-length drive/UNC paths are valid.
inline bool IsFileSystemPath(const std::wstring& path) {
  if (path.empty() || path.find(L'\0') != std::wstring::npos) return false;
  const bool extended = path.rfind(L"\\\\?\\", 0) == 0;
  if (path.find_first_of(L"*?\"<>|", extended ? 4 : 0) !=
      std::wstring::npos) return false;
  if (IsDrivePath(path)) return true;
  if (extended) {
    const auto tail = path.substr(4);
    if (IsDrivePath(tail)) return true;
    if (tail.rfind(L"UNC\\", 0) == 0 || tail.rfind(L"unc\\", 0) == 0) {
      return IsUncTail(tail.substr(4));
    }
    return false;
  }
  return path.size() >= 2 && IsSlash(path[0]) && IsSlash(path[1]) &&
         IsUncTail(path.substr(2));
}

// CommandLineToArgvW quoting: double trailing backslashes before the closing
// quote, and escape quotes. ShellExecute receives arguments, not a shell script.
inline std::wstring QuoteArgument(const std::wstring& argument) {
  std::wstring quoted = L"\"";
  size_t slashes = 0;
  for (const wchar_t c : argument) {
    if (c == L'\\') {
      ++slashes;
      continue;
    }
    if (c == L'"') {
      quoted.append(slashes * 2 + 1, L'\\');
    } else {
      quoted.append(slashes, L'\\');
    }
    slashes = 0;
    quoted += c;
  }
  quoted.append(slashes * 2, L'\\');
  quoted += L'"';
  return quoted;
}

struct Request {
  bool permanent;
  std::vector<std::wstring> paths;
};

inline std::optional<Request> ParseRequest(const std::vector<std::wstring>& args) {
  if (args.size() < 3 || args[0] != kFlag ||
      (args[1] != L"permanent" && args[1] != L"recycle")) return std::nullopt;
  Request request{args[1] == L"permanent", {}};
  for (size_t i = 2; i < args.size(); ++i) {
    if (!IsFileSystemPath(args[i])) return std::nullopt;
    request.paths.push_back(args[i]);
  }
  return request;
}

struct Batch {
  std::wstring parameters;
  std::vector<std::wstring> paths;
};

struct Plan {
  std::vector<Batch> batches;
  std::vector<std::wstring> rejected;
};

inline Plan BuildPlan(const std::vector<std::wstring>& paths, bool permanent,
                      size_t max_chars = kMaxParameterChars) {
  const std::wstring prefix = std::wstring(kFlag) +
      (permanent ? L" permanent" : L" recycle");
  Plan result;
  for (const auto& path : paths) {
    if (!IsFileSystemPath(path)) {
      result.rejected.push_back(path);
      continue;
    }
    const auto arg = L" " + QuoteArgument(path);
    if (prefix.size() + arg.size() > max_chars) {
      result.rejected.push_back(path);
      continue;
    }
    if (result.batches.empty() ||
        result.batches.back().parameters.size() + arg.size() > max_chars) {
      result.batches.push_back({prefix, {}});
    }
    auto& batch = result.batches.back();
    batch.parameters += arg;
    batch.paths.push_back(path);
  }
  return result;
}

}  // namespace elevated_delete

#endif  // ELEVATED_DELETE_REQUEST_H_
