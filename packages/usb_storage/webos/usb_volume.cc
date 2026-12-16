// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "usb_volume.h"

#include <sys/statvfs.h>
#include <unistd.h>

#include <chrono>
#include <cstring>
#include <fstream>
#include <map>
#include <sstream>
#include <thread>

#include "log.h"

#ifdef TAG
#undef TAG
#endif
#define TAG "UsbVolume::"

// /proc/mounts format: device mountpoint fstype options dump pass
// Example:
//   /dev/sda1 /tmp/usb/sda/sda1 vfat rw,... 0 0

namespace usb_volume {

// Match removable USB block-device paths such as /dev/sda1.
// Excludes mmcblk, dm, loop, and all other non-USB device classes.
static bool StartsWithSd(const std::string& device) {
  // Accept /dev/sda, /dev/sdb, /dev/sda1, /dev/sdb2, etc.
  return device.rfind("/dev/sd", 0) == 0;
}

// Read filesystem statistics for the mounted USB volume.
// Populates total, free, and available capacity using statvfs().
static bool PopulateStats(UsbVolume* vol) {
  struct statvfs st;
  if (::statvfs(vol->mount_point.c_str(), &st) != 0) {
    LogWarn(TAG) << "statvfs failed for " << vol->mount_point
                 << ": " << std::strerror(errno);
    vol->total_bytes     = 0;
    vol->free_bytes      = 0;
    vol->available_bytes = 0;
    return false;
  }
  const int64_t block = static_cast<int64_t>(st.f_frsize);
  vol->total_bytes     = block * static_cast<int64_t>(st.f_blocks);
  vol->free_bytes      = block * static_cast<int64_t>(st.f_bfree);
  vol->available_bytes = block * static_cast<int64_t>(st.f_bavail);
  return true;
}

// Return true only for the canonical in-jail USB mount path.
//
// Evidence from TV /proc/mounts (seen inside the app jailer):
//   /dev/sda1 /tmp/usb/sda/sda1 vfat ...           ← canonical (keep)
//   /dev/sda1 /mnt/lg/user/var/palm/jail/netflix/tmp/usb/sda/sda1 vfat ...  ← host-prefixed duplicate (skip)
//   /dev/sda1 /mnt/lg/flash/data/var/palm/jail/.../tmp/usb/sda/sda1 vfat ... ← duplicate (skip)
//
// The canonical path always begins with /tmp/usb/.
// All jail-propagated paths begin with /mnt/lg/ or /var/palm/jail/.
// We keep only mount points that start with /tmp/usb/ to get exactly one
// entry per partition regardless of how many running jails share the mount.
static bool IsCanonicalUsbMount(const std::string& mount_point) {
  return mount_point.rfind("/tmp/usb/", 0) == 0;
}

std::vector<UsbVolume> GetMountedVolumes() {
  std::vector<UsbVolume> result;

  std::ifstream mounts("/proc/mounts");
  if (!mounts.is_open()) {
    LogError(TAG) << "Cannot open /proc/mounts";
    return result;
  }

  // device → already seen? Keeps only the first canonical entry per device.
  std::map<std::string, bool> seen;

  std::string line;
  while (std::getline(mounts, line)) {
    if (line.empty() || line[0] == '#') {
      continue;
    }

    std::istringstream iss(line);
    std::string device, mount_point, fs_type, options;
    int dump = 0, pass = 0;
    if (!(iss >> device >> mount_point >> fs_type >> options >> dump >> pass)) {
      continue;
    }

    if (!StartsWithSd(device)) {
      continue;
    }

    // Skip jail-propagated duplicate entries — keep only /tmp/usb/…
    if (!IsCanonicalUsbMount(mount_point)) {
      continue;
    }

    // Guard against duplicate canonical entries (should not happen, but safe)
    if (seen.count(device)) {
      LogWarn(TAG) << "Duplicate canonical mount for " << device
                   << " at " << mount_point << " — skipping";
      continue;
    }
    seen[device] = true;

    UsbVolume vol;
    vol.device      = device;
    vol.mount_point = mount_point;
    vol.file_system = fs_type;
    PopulateStats(&vol);
    LogDebug(TAG) << "Volume: " << device << " -> " << mount_point
                  << " [" << fs_type << "]"
                  << " total=" << vol.total_bytes
                  << " free=" << vol.free_bytes;
    result.push_back(std::move(vol));
  }

  return result;
}

// Look up a single volume by device path in the current /proc/mounts snapshot.
// Returns false and leaves |out| unchanged when the device is not mounted.
bool GetVolume(const std::string& device, UsbVolume* out) {
  if (!out) {
    return false;
  }
  auto volumes = GetMountedVolumes();
  for (const auto& v : volumes) {
    if (v.device == device) {
      *out = v;
      return true;
    }
  }
  return false;
}

// Wait for lowlevelstorage to complete USB mounting.
// Poll /proc/mounts at 200 ms intervals until the device appears or timeout.
bool WaitForMount(const std::string& device, int timeout_ms) {
  const auto deadline =
      std::chrono::steady_clock::now() +
      std::chrono::milliseconds(timeout_ms);

  while (std::chrono::steady_clock::now() < deadline) {
    auto volumes = GetMountedVolumes();
    for (const auto& v : volumes) {
      if (v.device == device) {
        LogInfo(TAG) << "Device " << device
                     << " mounted at " << v.mount_point;
        return true;
      }
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(200));
  }

  LogWarn(TAG) << "Timeout waiting for mount of " << device;
  return false;
}

}  // namespace usb_volume
