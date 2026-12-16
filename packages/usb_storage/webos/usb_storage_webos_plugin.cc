// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "include/usb_storage_webos/usb_storage_webos_plugin.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter/standard_method_codec.h>

#include <memory>
#include <atomic>
#include <string>
#include <thread>
#include <vector>

#include "log.h"
#include "usb_monitor.h"
#include "usb_volume.h"

#ifdef TAG
#undef TAG
#endif
#define TAG "UsbStorageWebosPlugin::"

// ---------------------------------------------------------------------------
// Helper: encode a UsbVolume as an EncodableMap
// ---------------------------------------------------------------------------
static flutter::EncodableMap EncodeVolume(const usb_volume::UsbVolume& vol) {
  flutter::EncodableMap m;
  m[flutter::EncodableValue("device")]
      = flutter::EncodableValue(vol.device);
  m[flutter::EncodableValue("mountPoint")]
      = flutter::EncodableValue(vol.mount_point);
  m[flutter::EncodableValue("fileSystem")]
      = flutter::EncodableValue(vol.file_system);
  m[flutter::EncodableValue("totalBytes")]
      = flutter::EncodableValue(vol.total_bytes);
  m[flutter::EncodableValue("freeBytes")]
      = flutter::EncodableValue(vol.free_bytes);
  m[flutter::EncodableValue("availableBytes")]
      = flutter::EncodableValue(vol.available_bytes);
  return m;
}

// ---------------------------------------------------------------------------
// Plugin class
// ---------------------------------------------------------------------------
class UsbStorageWebosPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrar* registrar);

  explicit UsbStorageWebosPlugin(flutter::PluginRegistrar* registrar);
  virtual ~UsbStorageWebosPlugin();

  // Disallow copy and assign.
  UsbStorageWebosPlugin(const UsbStorageWebosPlugin&) = delete;
  UsbStorageWebosPlugin& operator=(const UsbStorageWebosPlugin&) = delete;

 private:
  // Shared between plugin (main thread) and udev thread.
  // Declared static so the lambda in RegisterWithRegistrar can capture it.
  static std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      channel_;

  std::atomic<bool> keep_running_;
  std::thread monitor_thread_;

  void StartMonitor();
  void OnUsbEvent(const usb_monitor::UsbEvent& event);

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
};

// Static member definition.
std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
    UsbStorageWebosPlugin::channel_;

// ---------------------------------------------------------------------------
// RegisterWithRegistrar  (mirrors gamepads_webos exactly)
// ---------------------------------------------------------------------------
void UsbStorageWebosPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrar* registrar) {
  channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(),
          "usb_storage_webos",
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<UsbStorageWebosPlugin>(registrar);

  channel_->SetMethodCallHandler(
      [plugin_pointer = plugin.get()](const auto& call, auto result) {
        plugin_pointer->HandleMethodCall(call, std::move(result));
      });

  registrar->AddPlugin(std::move(plugin));
}

// ---------------------------------------------------------------------------
// Constructor / Destructor
// ---------------------------------------------------------------------------
// Constructor spawns the monitor thread and immediately detaches it.
// The detached thread's lifetime is controlled via keep_running_.
UsbStorageWebosPlugin::UsbStorageWebosPlugin(flutter::PluginRegistrar* /*registrar*/)
    : keep_running_(true) {
  LogInfo(TAG) << "Plugin created, starting udev monitor thread";
  monitor_thread_ = std::thread([this]() { StartMonitor(); });
  monitor_thread_.detach();
}

// Signal the monitor thread to exit.
// Thread wakes from select() timeout and exits cleanly within 500 ms.
UsbStorageWebosPlugin::~UsbStorageWebosPlugin() {
  LogInfo(TAG) << "Plugin destroyed, stopping udev monitor";
  keep_running_.store(false, std::memory_order_relaxed);
  // The detached thread wakes from select() within 500 ms and exits cleanly.
}

// ---------------------------------------------------------------------------
// Monitor thread entry point
// ---------------------------------------------------------------------------
// Bridge from std::thread lambda to the blocking MonitorLoop call.
// Passes keep_running_ so the loop can be stopped cleanly from the destructor.
void UsbStorageWebosPlugin::StartMonitor() {
  usb_monitor::MonitorLoop(
      &keep_running_,
      [this](const usb_monitor::UsbEvent& event) { OnUsbEvent(event); });
}

// ---------------------------------------------------------------------------
// Dispatch udev events → Dart via InvokeMethod  (gamepads_webos pattern)
// ---------------------------------------------------------------------------
void UsbStorageWebosPlugin::OnUsbEvent(const usb_monitor::UsbEvent& event) {
  auto* ch = channel_.get();
  if (!ch) {
    return;
  }

  flutter::EncodableMap payload;

  if (event.type == usb_monitor::UsbEventType::kInserted) {
    LogInfo(TAG) << "USB inserted: " << event.device
                 << " at " << event.mount_point;
    payload[flutter::EncodableValue("event")]
        = flutter::EncodableValue(std::string("usbInserted"));
    payload[flutter::EncodableValue("device")]
        = flutter::EncodableValue(event.device);
    payload[flutter::EncodableValue("mountPoint")]
        = flutter::EncodableValue(event.mount_point);
    payload[flutter::EncodableValue("fileSystem")]
        = flutter::EncodableValue(event.file_system);
  } else {
    LogInfo(TAG) << "USB removed: " << event.device;
    payload[flutter::EncodableValue("event")]
        = flutter::EncodableValue(std::string("usbRemoved"));
    payload[flutter::EncodableValue("device")]
        = flutter::EncodableValue(event.device);
    payload[flutter::EncodableValue("mountPoint")]
        = flutter::EncodableValue(std::string(""));
    payload[flutter::EncodableValue("fileSystem")]
        = flutter::EncodableValue(std::string(""));
  }

  ch->InvokeMethod(
      "onUsbEvent",
      std::make_unique<flutter::EncodableValue>(
          flutter::EncodableValue(payload)));
}

// ---------------------------------------------------------------------------
// MethodChannel handler (called on platform thread)
// ---------------------------------------------------------------------------
void UsbStorageWebosPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  const auto& method = method_call.method_name();

  // ── getVolumes ──────────────────────────────────────────────────────────
  if (method == "getVolumes") {
    auto volumes = usb_volume::GetMountedVolumes();
    flutter::EncodableList list;
    for (const auto& v : volumes) {
      list.push_back(flutter::EncodableValue(EncodeVolume(v)));
    }
    result->Success(flutter::EncodableValue(list));
    return;
  }

  // ── getVolume(device) ───────────────────────────────────────────────────
  if (method == "getVolume") {
    const auto* args =
        std::get_if<flutter::EncodableMap>(method_call.arguments());
    if (!args) {
      result->Error("invalid_argument", "Expected a map argument");
      return;
    }

    std::string device;
    auto it = args->find(flutter::EncodableValue("device"));
    if (it != args->end()) {
      const auto* s = std::get_if<std::string>(&it->second);
      if (s) {
        device = *s;
      }
    }

    if (device.empty()) {
      result->Error("invalid_argument", "Missing 'device' key");
      return;
    }

    usb_volume::UsbVolume vol;
    if (usb_volume::GetVolume(device, &vol)) {
      result->Success(flutter::EncodableValue(EncodeVolume(vol)));
    } else {
      // Device not currently mounted — return null.
      result->Success();
    }
    return;
  }

  result->NotImplemented();
}

// ---------------------------------------------------------------------------
// C export — called by the Flutter embedder plugin loader
// ---------------------------------------------------------------------------
void UsbStorageWebosPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  UsbStorageWebosPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrar>(registrar));
}
