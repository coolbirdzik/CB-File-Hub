// Pure native unit test: no UAC, filesystem changes or Flutter engine.
#include "../elevated_delete_request.h"
#include <windows.h>
#include <shellapi.h>
#include <iostream>
#include <stdexcept>

namespace {
void Check(bool value, const char* message) {
  if (!value) throw std::runtime_error(message);
}

std::vector<std::wstring> Decode(const std::wstring& parameters) {
  const std::wstring command = L"\"C:\\Program Files\\CB File Hub\\app.exe\" " + parameters;
  int argc = 0;
  wchar_t** argv = CommandLineToArgvW(command.c_str(), &argc);
  Check(argv != nullptr, "cannot parse command line");
  std::vector<std::wstring> args;
  for (int i = 1; i < argc; ++i) args.emplace_back(argv[i]);
  LocalFree(argv);
  return args;
}
}  // namespace

int main() {
  try {
    using namespace elevated_delete;
    const std::vector<std::wstring> paths = {
      L"E:\\reco\\file @ 00_04_04-00_25_31.mp4",
      L"C:\\folder with spaces\\100% & phim tiếng Việt.mkv",
      L"C:\\folder\\",
      L"\\\\server\\share\\folder with spaces\\file.txt",
      L"\\\\?\\C:\\long path\\file.txt",
      L"\\\\?\\UNC\\server\\share\\file.txt",
    };
    for (bool permanent : {false, true}) {
      const auto plan = BuildPlan(paths, permanent);
      Check(plan.rejected.empty(), "valid paths rejected");
      Check(plan.batches.size() == 1, "unexpected extra UAC batch");
      const auto request = ParseRequest(Decode(plan.batches.front().parameters));
      Check(request.has_value(), "command line did not parse");
      Check(request->permanent == permanent, "delete mode changed");
      Check(request->paths == paths, "path quoting changed targets");
    }
    const auto split = BuildPlan(paths, true, 115);
    Check(split.rejected.empty(), "valid batch item rejected");
    Check(split.batches.size() > 1, "command length must split the batch");
    std::vector<std::wstring> recovered;
    for (const auto& batch : split.batches) {
      Check(batch.parameters.size() <= 115, "batch exceeds the limit");
      const auto request = ParseRequest(Decode(batch.parameters));
      Check(request.has_value(), "split batch did not parse");
      recovered.insert(recovered.end(), request->paths.begin(), request->paths.end());
    }
    Check(recovered == paths, "batching changed approved targets");
    const std::vector<std::wstring> invalid = {
      L"relative.txt", L"C:relative.txt", L"--something",
      L"::{GUID}", L"\\\\.\\PhysicalDrive0", L"\\\\?\\GLOBALROOT\\Device\\Harddisk0",
      L"C:\\folder\\*.mp4", L"\\\\?\\C:\\folder\\?.txt", L"C:\\file\".txt",
    };
    for (const auto& path : invalid) {
      Check(!IsFileSystemPath(path), "invalid elevated delete path accepted");
      Check(!ParseRequest({kFlag, L"permanent", path}), "invalid helper request accepted");
    }
    const auto rejected = BuildPlan(invalid, true);
    Check(rejected.batches.empty() && rejected.rejected == invalid, "invalid paths queued");
    Check(!ParseRequest({kFlag, L"unexpected", paths.front()}), "invalid delete mode accepted");
    Check(!ParseRequest({kFlag, L"recycle"}), "empty delete request accepted");
    std::cout << "Elevated delete request tests passed.\n";
    return 0;
  } catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
  }
}
