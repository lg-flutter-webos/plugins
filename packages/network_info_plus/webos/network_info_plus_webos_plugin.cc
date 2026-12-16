// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "include/network_info_plus_webos/network_info_plus_webos_plugin.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter/standard_method_codec.h>

#include <memory>
#include <string>

#include "network_info.h"
#include "log.h"

#ifdef TAG
#undef TAG
#endif
#define TAG "NetworkInfoPlusWebosPlugin"

static constexpr char kChannelName[] =
    "dev.fluttercommunity.plus/network_info";

class NetworkInfoPlusWebosPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrar* registrar);

  NetworkInfoPlusWebosPlugin() = default;
  ~NetworkInfoPlusWebosPlugin() override = default;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  NetworkInfo network_info_;
};

void NetworkInfoPlusWebosPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrar* registrar) {
  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(),
          kChannelName,
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<NetworkInfoPlusWebosPlugin>();

  channel->SetMethodCallHandler(
      [p = plugin.get()](const auto& call, auto result) {
        p->HandleMethodCall(call, std::move(result));
      });

  plugin->channel_ = std::move(channel);
  registrar->AddPlugin(std::move(plugin));
}

void NetworkInfoPlusWebosPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  LogInfo(TAG) << "HandleMethodCall: " << method;

  if (method == "wifiName") {
    network_info_.GetWifiName(std::move(result));
  } else if (method == "wifiBSSID") {
    network_info_.GetWifiBSSID(std::move(result));
  } else if (method == "wifiIPAddress") {
    network_info_.GetWifiIP(std::move(result));
  } else if (method == "wifiIPv6Address") {
    network_info_.GetWifiIPv6(std::move(result));
  } else if (method == "wifiSubmask") {
    network_info_.GetWifiSubmask(std::move(result));
  } else if (method == "wifiGatewayAddress") {
    network_info_.GetWifiGatewayIP(std::move(result));
  } else if (method == "wifiBroadcast") {
    network_info_.GetWifiBroadcast(std::move(result));
  } else {
    result->NotImplemented();
  }
}

// C-linkage entry point called by the generated plugin registrant.
void NetworkInfoPlusWebosPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  NetworkInfoPlusWebosPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrar>(registrar));
}
