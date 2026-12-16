// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#ifndef USB_STORAGE_WEBOS_USB_VOLUME_H_
#define USB_STORAGE_WEBOS_USB_VOLUME_H_

#include <string>
#include <vector>

namespace usb_volume {

// Represents a single mounted USB partition.
struct UsbVolume {
  std::string device;      // e.g. "/dev/sda1"
  std::string mount_point; // e.g. "/tmp/usb/sda/sda1"
  std::string file_system; // e.g. "vfat"
  int64_t     total_bytes     = 0;
  int64_t     free_bytes      = 0;
  int64_t     available_bytes = 0;
};

// Parse /proc/mounts and return all entries whose device starts with "/dev/sd".
// Populates total_bytes / free_bytes / available_bytes via statvfs().
std::vector<UsbVolume> GetMountedVolumes();

// Return a single volume by device path, or nullopt if not found / not mounted.
// Uses GetMountedVolumes() internally.
bool GetVolume(const std::string& device, UsbVolume* out);

// Wait up to |timeout_ms| milliseconds for |device| to appear in /proc/mounts.
// Returns true when the device is found, false on timeout.
bool WaitForMount(const std::string& device, int timeout_ms = 3000);

}  // namespace usb_volume

#endif  // USB_STORAGE_WEBOS_USB_VOLUME_H_
