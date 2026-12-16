// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "usb_monitor.h"

#include <fcntl.h>
#include <libudev.h>
#include <sys/select.h>
#include <unistd.h>

#include <atomic>
#include <cstring>
#include <string>

#include "log.h"
#include "usb_volume.h"

#ifdef TAG
#undef TAG
#endif
#define TAG "UsbMonitor::"

namespace usb_monitor {

// Extract the device node path (e.g. "/dev/sda1") from a udev device object.
// Returns an empty string if the device has no associated node.
static std::string ToDevNode(struct udev_device* dev) {
  const char* node = udev_device_get_devnode(dev);
  return node ? std::string(node) : std::string();
}

// Select wrapper that returns true if the fd is readable within timeout_ms,
// or false on timeout / error.
static bool SelectReadable(int fd, int timeout_ms) {
  fd_set fds;
  FD_ZERO(&fds);
  FD_SET(fd, &fds);

  struct timeval tv;
  tv.tv_sec  = timeout_ms / 1000;
  tv.tv_usec = (timeout_ms % 1000) * 1000;

  int ret = ::select(fd + 1, &fds, nullptr, nullptr, &tv);
  return ret > 0;
}

// Subscribe to udev block-device events and monitor USB partitions.
// Runs on a dedicated thread until *keep_running becomes false.
void MonitorLoop(const std::atomic<bool>*                keep_running,
                 const std::function<void(UsbEvent)>& event_cb) {
  struct udev* udev = udev_new();
  if (!udev) {
    LogError(TAG) << "udev_new() failed";
    return;
  }

  struct udev_monitor* monitor =
      udev_monitor_new_from_netlink(udev, "udev");
  if (!monitor) {
    LogError(TAG) << "udev_monitor_new_from_netlink() failed";
    udev_unref(udev);
    return;
  }

  // Filter for block devices of type "partition" — these are the
  // /dev/sda1, /dev/sdb1, … nodes that the lowlevelstorage daemon mounts.
  int ret = udev_monitor_filter_add_match_subsystem_devtype(
      monitor, "block", "partition");
  if (ret < 0) {
    LogError(TAG) << "udev_monitor_filter_add_match_subsystem_devtype failed: "
                  << ret;
    udev_monitor_unref(monitor);
    udev_unref(udev);
    return;
  }

  ret = udev_monitor_enable_receiving(monitor);
  if (ret < 0) {
    LogError(TAG) << "udev_monitor_enable_receiving failed: " << ret;
    udev_monitor_unref(monitor);
    udev_unref(udev);
    return;
  }

  int monitor_fd = udev_monitor_get_fd(monitor);
  if (monitor_fd < 0) {
    LogError(TAG) << "udev_monitor_get_fd failed";
    udev_monitor_unref(monitor);
    udev_unref(udev);
    return;
  }

  LogInfo(TAG) << "udev monitor started, fd=" << monitor_fd;

  while (keep_running->load(std::memory_order_relaxed)) {
    // Block up to 500 ms so we can check keep_running periodically.
    if (!SelectReadable(monitor_fd, 500)) {
      continue;
    }

    struct udev_device* dev = udev_monitor_receive_device(monitor);
    if (!dev) {
      continue;
    }

    const char* action = udev_device_get_action(dev);
    const std::string devnode = ToDevNode(dev);

    if (!action || devnode.empty()) {
      udev_device_unref(dev);
      continue;
    }

    // Only handle /dev/sd* — skip mmcblk, loop, dm, etc.
    if (devnode.rfind("/dev/sd", 0) != 0) {
      udev_device_unref(dev);
      continue;
    }

    LogDebug(TAG) << "udev event: action=" << action
                  << " devnode=" << devnode;

    if (std::strcmp(action, "add") == 0) {
      // The lowlevelstorage daemon mounts the partition asynchronously.
      // Wait up to 3 s for the mount to appear in /proc/mounts.
      if (!usb_volume::WaitForMount(devnode, 3000)) {
        LogWarn(TAG) << "Device " << devnode
                     << " was added but never appeared in /proc/mounts";
        udev_device_unref(dev);
        continue;
      }

      usb_volume::UsbVolume vol;
      if (usb_volume::GetVolume(devnode, &vol)) {
        UsbEvent event;
        event.type        = UsbEventType::kInserted;
        event.device      = vol.device;
        event.mount_point = vol.mount_point;
        event.file_system = vol.file_system;
        event_cb(event);
      } else {
        LogWarn(TAG) << "WaitForMount succeeded but GetVolume failed for "
                     << devnode;
      }

    } else if (std::strcmp(action, "remove") == 0) {
      UsbEvent event;
      event.type        = UsbEventType::kRemoved;
      event.device      = devnode;
      event.mount_point = "";
      event.file_system = "";
      event_cb(event);
    }

    udev_device_unref(dev);
  }

  LogInfo(TAG) << "udev monitor loop exiting";
  udev_monitor_unref(monitor);
  udev_unref(udev);
}

}  // namespace usb_monitor
