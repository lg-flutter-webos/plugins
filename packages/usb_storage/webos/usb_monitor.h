// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#ifndef USB_STORAGE_WEBOS_USB_MONITOR_H_
#define USB_STORAGE_WEBOS_USB_MONITOR_H_

#include <atomic>
#include <functional>
#include <string>

namespace usb_monitor {

enum class UsbEventType {
  kInserted,
  kRemoved,
};

struct UsbEvent {
  UsbEventType type;
  std::string  device;      // e.g. "/dev/sda1"
  std::string  mount_point; // populated on kInserted, empty on kRemoved
  std::string  file_system; // populated on kInserted, empty on kRemoved
};

// Subscribe to udev block-device events and monitor USB partitions.
// Runs on a dedicated thread until *keep_running becomes false.
void MonitorLoop(const std::atomic<bool>*                  keep_running,
                 const std::function<void(UsbEvent)>&     event_cb);

}  // namespace usb_monitor

#endif  // USB_STORAGE_WEBOS_USB_MONITOR_H_
