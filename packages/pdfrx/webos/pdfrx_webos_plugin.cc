// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// Registrar glue for pdfrx on webOS.
//
// pdfrx is a pure-Dart FFI package — all PDF rendering runs in a Dart Isolate
// via pdfium_dart.  No inference or rendering calls reach this C++ layer.
// This file exists solely to satisfy the Flutter plugin registration contract
// (pluginClass in pubspec.yaml) and to expose a getPlatformVersion diagnostic
// call on the 'pdfrx_webos' MethodChannel.

#include "include/pdfrx_webos/pdfrx_webos_plugin.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter/standard_method_codec.h>
#include <flutter_webos.h>

#include <sys/utsname.h>
#include <memory>
#include <string>

static constexpr char kChannelName[] = "pdfrx_webos";

class PdfrxWebosPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrar* registrar);
  PdfrxWebosPlugin() = default;
  ~PdfrxWebosPlugin() override = default;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

void PdfrxWebosPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrar* registrar) {
  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), kChannelName,
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<PdfrxWebosPlugin>();
  channel->SetMethodCallHandler(
      [p = plugin.get()](const auto& call, auto result) {
        p->HandleMethodCall(call, std::move(result));
      });
  plugin->channel_ = std::move(channel);
  registrar->AddPlugin(std::move(plugin));
}

void PdfrxWebosPlugin::HandleMethodCall(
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

void PdfrxWebosPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  PdfrxWebosPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrar>(registrar));
}
