// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// webOS Flutter plugin for webcrypto.
//
// This plugin's sole job at the C++ level is to:
//   1. Register on the "webcrypto_webos" MethodChannel.
//   2. Handle the "getPlatformVersion" diagnostic call.
//
// All actual cryptographic operations happen entirely in Dart via the
// webcrypto package's impl_ffi layer.  The native BoringSSL shared library
// (libwebcrypto.so) is loaded by the Dart-side WebcryptoWebosPlugin before
// any webcrypto call is made (see lib/webcrypto_webos.dart).

#include "include/webcrypto_webos/webcrypto_webos_plugin.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter/standard_method_codec.h>
#include <flutter_webos.h>

#include <sys/utsname.h>
#include <memory>
#include <string>

static constexpr char kChannelName[] = "webcrypto_webos";

// ── Plugin class ──────────────────────────────────────────────────────────────

class WebcryptoWebosPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrar* registrar);
  WebcryptoWebosPlugin() = default;
  ~WebcryptoWebosPlugin() override = default;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // Keep the channel alive for the plugin's lifetime.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

// ── Registration ──────────────────────────────────────────────────────────────

void WebcryptoWebosPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrar* registrar) {
  std::cerr << "webcrypto_webos: RegisterWithRegistrar called on channel '"
            << kChannelName << "'\n";

  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), kChannelName,
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<WebcryptoWebosPlugin>();
  channel->SetMethodCallHandler(
      [p = plugin.get()](const auto& call, auto result) {
        p->HandleMethodCall(call, std::move(result));
      });
  plugin->channel_ = std::move(channel);
  registrar->AddPlugin(std::move(plugin));

  std::cerr << "webcrypto_webos: RegisterWithRegistrar done\n";
}

// ── Method dispatch ───────────────────────────────────────────────────────────

void WebcryptoWebosPlugin::HandleMethodCall(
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

// ── C export (symbol looked up by the Flutter engine) ─────────────────────────

void WebcryptoWebosPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  std::cerr << "webcrypto_webos: C entry point "
               "WebcryptoWebosPluginRegisterWithRegistrar called\n";
  WebcryptoWebosPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrar>(registrar));
  std::cerr << "webcrypto_webos: C entry point done\n";
}
