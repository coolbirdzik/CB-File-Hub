// Pure native unit test: no filesystem changes or elevation prompts.
#include "../file_operations_plugin.cpp"

#include <iostream>
#include <stdexcept>

void Check(bool condition, const char *message) {
  if (!condition) throw std::runtime_error(message);
}

int main() {
  try {
    flutter::EncodableList errors;
    const std::wstring root = L"C:\\approved\\cache";
    auto sink = Microsoft::WRL::Make<file_operations_plugin::DeleteProgressSink>(
        root, &errors);
    // Child errors must retain the approved root and normalize Shell security
    // HRESULTs to the same Win32 code used by direct permanent deletion.
    for (const HRESULT hr : {E_ACCESSDENIED, COPYENGINE_E_ACCESS_DENIED_SRC,
                             COPYENGINE_E_ACCESS_DENIED_DEST}) {
      sink->PostDeleteItem(0, nullptr, hr, nullptr);
    }
    sink->PostDeleteItem(0, nullptr, S_OK, nullptr);
    Check(errors.size() == 3, "Success must not produce a delete error");
    for (const auto &entry : errors) {
      const auto &error = std::get<flutter::EncodableMap>(entry);
      Check(std::get<std::string>(error.at(flutter::EncodableValue("source"))) ==
                "C:\\approved\\cache", "Error broadened the approved target");
      Check(std::get<int32_t>(error.at(flutter::EncodableValue("errorCode"))) ==
                ERROR_ACCESS_DENIED, "Security HRESULT did not normalize to 5");
    }
    errors.clear();
    sink->PostDeleteItem(0, nullptr, HRESULT_FROM_WIN32(ERROR_SHARING_VIOLATION), nullptr);
    const auto &locked = std::get<flutter::EncodableMap>(errors.front());
    Check(std::get<int32_t>(locked.at(flutter::EncodableValue("errorCode"))) ==
              ERROR_SHARING_VIOLATION, "Lock failure was treated as permission denial");

    // Progress: work counts come from the operation's own sink, finished
    // targets from the per-target ones.
    using namespace file_operations_plugin;
    DeleteProgressRegistry registry;
    auto progress = std::make_shared<DeleteProgress>();
    registry.running["run"] = progress;
    const auto read = [&registry](const char *key) {
      const auto value = ReadDeleteProgress(registry, "run");
      return std::get<int64_t>(std::get<flutter::EncodableMap>(value).at(
          flutter::EncodableValue(key)));
    };
    auto overall = Microsoft::WRL::Make<DeleteProgressSink>(
        std::wstring(), nullptr, progress);
    overall->UpdateProgress(30202, 0);
    Check(read("total") == 30202 && read("done") == 0 && read("ticks") == 1,
          "Counting phase was not reported");
    overall->PostDeleteItem(0, nullptr, E_ACCESSDENIED, nullptr);
    Check(read("completed") == 0, "The operation sink finished a target");
    auto target = Microsoft::WRL::Make<DeleteProgressSink>(
        root, nullptr, progress, L"", 2);
    target->PostDeleteItem(0, nullptr, S_OK, nullptr);
    Check(read("completed") == 2, "A finished target was not counted");
    auto nested = Microsoft::WRL::Make<DeleteProgressSink>(
        root, nullptr, progress, root, 3);
    nested->PostDeleteItem(0, nullptr, S_OK, nullptr);
    Check(read("completed") == 2, "A child finished its target");
    Check(ReadDeleteProgress(registry, "other").IsNull(), "Unknown id answered");
    std::cout << "PASS: delete error mapping, approved target scope, progress\n";
    return 0;
  } catch (const std::exception &error) {
    std::cerr << "FAIL: " << error.what() << '\n';
    return 1;
  }
}
