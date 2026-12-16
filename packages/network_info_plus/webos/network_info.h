// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#ifndef FLUTTER_PLUGIN_NETWORK_INFO_H_
#define FLUTTER_PLUGIN_NETWORK_INFO_H_

#include <memory>
#include <string>

#include <flutter/encodable_value.h>
#include <flutter/method_result.h>

class NetworkInfo {
 public:
  NetworkInfo() = default;
  ~NetworkInfo() = default;

  NetworkInfo(const NetworkInfo&) = delete;
  NetworkInfo& operator=(const NetworkInfo&) = delete;

  void GetWifiName(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void GetWifiBSSID(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void GetWifiIP(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void GetWifiIPv6(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void GetWifiSubmask(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void GetWifiGatewayIP(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void GetWifiBroadcast(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

 private:
  static std::string FindWifiInterface();
  static std::string GetSSID(const std::string& iface);
  static std::string GetBSSID(const std::string& iface);
  static std::string GetGateway(const std::string& iface);

  static void Reply(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result,
      const std::string& value);
};

#endif  // FLUTTER_PLUGIN_NETWORK_INFO_H_
