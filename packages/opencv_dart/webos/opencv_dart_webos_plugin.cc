// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// webOS Flutter plugin registrar for opencv_dart_webos.
//
// Registered as dartPluginClass: OpenCvDartWebosPlugin in pubspec.yaml.
// All OpenCV operations are done in Dart via package:dartcv4 after
// initOpenCvDartWebos() has loaded libdartcv.so from the app bundle.

#include "include/opencv_dart_webos/opencv_dart_webos_plugin.h"
#include "include/opencv_dart_webos/open_cv_dart_webos_plugin_registrar.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter/standard_method_codec.h>
#include <flutter_webos.h>

#include <sys/utsname.h>
#include <memory>
#include <string>

namespace {

static constexpr char kChannelName[] = "opencv_dart_webos";

class OpencvDartWebosPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrar* registrar);

  OpencvDartWebosPlugin() = default;
  ~OpencvDartWebosPlugin() override = default;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

void OpencvDartWebosPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrar* registrar) {
  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), kChannelName,
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<OpencvDartWebosPlugin>();
  channel->SetMethodCallHandler(
      [p = plugin.get()](const auto& call, auto result) {
        p->HandleMethodCall(call, std::move(result));
      });
  plugin->channel_ = std::move(channel);
  registrar->AddPlugin(std::move(plugin));
}

void OpencvDartWebosPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "getPlatformVersion") {
    struct utsname u = {};
    uname(&u);
    result->Success(flutter::EncodableValue(std::string("Linux ") + u.version));
  } else {
    result->NotImplemented();
  }
}

}  // namespace

// Called by generated_plugin_registrant.cc — name derived from pubspec.yaml
// flutter.plugin.platforms.webos.pluginClass: OpenCvDartWebosPluginRegistrar
void OpenCvDartWebosPluginRegistrarRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  OpencvDartWebosPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrar>(registrar));
}

// Alias declared in opencv_dart_webos_plugin.h — keeps older generated
// plugin_registrant.cc files working without regeneration.
void OpencvDartWebosPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  OpenCvDartWebosPluginRegistrarRegisterWithRegistrar(registrar);
}
