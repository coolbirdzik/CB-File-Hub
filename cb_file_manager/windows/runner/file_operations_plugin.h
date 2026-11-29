#ifndef FILE_OPERATIONS_PLUGIN_H_
#define FILE_OPERATIONS_PLUGIN_H_

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <optional>
#include <string>
#include <vector>

namespace file_operations_plugin
{

    void RegisterWithRegistrar(flutter::PluginRegistrarWindows *registrar);

    // Headless elevated subprocess entry point, before the Flutter engine.
    std::optional<int> TryRunElevatedDelete(const std::vector<std::string>& args);

} // namespace file_operations_plugin

#endif // FILE_OPERATIONS_PLUGIN_H_
