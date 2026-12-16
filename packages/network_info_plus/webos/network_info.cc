// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "network_info.h"
#include "log.h"

#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <unistd.h>
#include <linux/wireless.h>
#include <linux/netlink.h>
#include <linux/rtnetlink.h>

#include <cerrno>
#include <cstring>
#include <cstdio>
#include <string>

#ifdef TAG
#undef TAG
#endif
#define TAG "NetworkInfo"

namespace {

struct SockGuard {
  int fd;
  explicit SockGuard(int fd_) : fd(fd_) {}
  ~SockGuard() { if (fd >= 0) ::close(fd); }
  SockGuard(const SockGuard&) = delete;
  SockGuard& operator=(const SockGuard&) = delete;
  bool ok() const { return fd >= 0; }
};

struct IfAddrsGuard {
  struct ifaddrs* list = nullptr;
  IfAddrsGuard() = default;
  ~IfAddrsGuard() { if (list) ::freeifaddrs(list); }
  IfAddrsGuard(const IfAddrsGuard&) = delete;
  IfAddrsGuard& operator=(const IfAddrsGuard&) = delete;
};

// Any open AF_INET socket is sufficient for wireless ioctls.
int OpenIoctlSocket() {
  return ::socket(AF_INET, SOCK_DGRAM | SOCK_CLOEXEC, 0);
}

std::string FindWifiInterface() {
  IfAddrsGuard ifa;
  if (::getifaddrs(&ifa.list) != 0) {
    LogError(TAG) << "getifaddrs failed: " << std::strerror(errno);
    return "";
  }

  SockGuard sock(OpenIoctlSocket());
  if (!sock.ok()) {
    LogError(TAG) << "socket for ioctl failed: " << std::strerror(errno);
    return "";
  }

  std::string first_wifi;

  for (struct ifaddrs* ifa_ptr = ifa.list; ifa_ptr; ifa_ptr = ifa_ptr->ifa_next) {
    if (!ifa_ptr->ifa_addr) continue;
    if (ifa_ptr->ifa_addr->sa_family != AF_PACKET) continue;

    const unsigned int flags = ifa_ptr->ifa_flags;
    if (flags & IFF_LOOPBACK)   continue;
    if (!(flags & IFF_UP))      continue;
    if (!(flags & IFF_RUNNING)) continue;

    const char* name = ifa_ptr->ifa_name;

    // SIOCGIWNAME succeeds only on wireless interfaces.
    struct iwreq wrq;
    std::memset(&wrq, 0, sizeof(wrq));
    std::strncpy(wrq.ifr_name, name, IFNAMSIZ - 1);
    if (::ioctl(sock.fd, SIOCGIWNAME, &wrq) < 0) continue;

    if (first_wifi.empty()) first_wifi = name;

    // Prefer an interface already associated (non-empty SSID).
    char essid_buf[IW_ESSID_MAX_SIZE + 1] = {};
    struct iwreq essid_req;
    std::memset(&essid_req, 0, sizeof(essid_req));
    std::strncpy(essid_req.ifr_name, name, IFNAMSIZ - 1);
    essid_req.u.essid.pointer = essid_buf;
    essid_req.u.essid.length  = sizeof(essid_buf);
    essid_req.u.essid.flags   = 0;

    if (::ioctl(sock.fd, SIOCGIWESSID, &essid_req) == 0 &&
        essid_req.u.essid.length > 0 &&
        essid_buf[0] != '\0') {
      LogInfo(TAG) << "FindWifiInterface: found connected WiFi interface: " << name
                   << " ssid_len=" << essid_req.u.essid.length;
      return name;
    }
  }

  if (!first_wifi.empty()) {
    LogInfo(TAG) << "FindWifiInterface: no connected WiFi, using first available: " << first_wifi;
  } else {
    LogWarn(TAG) << "FindWifiInterface: no WiFi interface found";
  }
  return first_wifi;
}

std::string GetSSIDImpl(const std::string& iface) {
  SockGuard sock(OpenIoctlSocket());
  if (!sock.ok()) return "";

  char essid_buf[IW_ESSID_MAX_SIZE + 1] = {};
  struct iwreq req;
  std::memset(&req, 0, sizeof(req));
  std::strncpy(req.ifr_name, iface.c_str(), IFNAMSIZ - 1);
  req.u.essid.pointer = essid_buf;
  req.u.essid.length  = sizeof(essid_buf);
  req.u.essid.flags   = 0;

  if (::ioctl(sock.fd, SIOCGIWESSID, &req) < 0) {
    LogDebug(TAG) << "SIOCGIWESSID on " << iface << " failed: " << std::strerror(errno);
    return "";
  }

  if (req.u.essid.length == 0 || essid_buf[0] == '\0') return "";

  // Kernel returns length without null terminator; buffer is IW_ESSID_MAX_SIZE + 1.
  essid_buf[req.u.essid.length < IW_ESSID_MAX_SIZE
                ? req.u.essid.length
                : IW_ESSID_MAX_SIZE] = '\0';
  return essid_buf;
}

std::string GetBSSIDImpl(const std::string& iface) {
  SockGuard sock(OpenIoctlSocket());
  if (!sock.ok()) return "";

  struct iwreq req;
  std::memset(&req, 0, sizeof(req));
  std::strncpy(req.ifr_name, iface.c_str(), IFNAMSIZ - 1);

  if (::ioctl(sock.fd, SIOCGIWAP, &req) < 0) {
    LogDebug(TAG) << "SIOCGIWAP on " << iface << " failed: " << std::strerror(errno);
    return "";
  }

  const unsigned char* mac =
      reinterpret_cast<const unsigned char*>(req.u.ap_addr.sa_data);

  bool all_zero = true;
  for (int i = 0; i < 6; ++i) {
    if (mac[i] != 0) { all_zero = false; break; }
  }
  if (all_zero) return "";  // disconnected

  char buf[18];
  std::snprintf(buf, sizeof(buf), "%02X:%02X:%02X:%02X:%02X:%02X",
                mac[0], mac[1], mac[2], mac[3], mac[4], mac[5]);
  return buf;
}

std::string GetGatewayImpl(const std::string& iface) {
  unsigned int wifi_ifindex = ::if_nametoindex(iface.c_str());
  if (wifi_ifindex == 0) {
    LogDebug(TAG) << "if_nametoindex(" << iface << ") failed";
    return "";
  }

  SockGuard sock(::socket(AF_NETLINK, SOCK_RAW | SOCK_CLOEXEC, NETLINK_ROUTE));
  if (!sock.ok()) {
    LogError(TAG) << "AF_NETLINK socket failed: " << std::strerror(errno);
    return "";
  }

  struct sockaddr_nl local;
  std::memset(&local, 0, sizeof(local));
  local.nl_family = AF_NETLINK;
  if (::bind(sock.fd, reinterpret_cast<struct sockaddr*>(&local),
             sizeof(local)) < 0) {
    LogError(TAG) << "netlink bind failed: " << std::strerror(errno);
    return "";
  }

  struct {
    struct nlmsghdr nlh;
    struct rtmsg    rtm;
  } req;
  std::memset(&req, 0, sizeof(req));
  req.nlh.nlmsg_len   = NLMSG_LENGTH(sizeof(struct rtmsg));
  req.nlh.nlmsg_type  = RTM_GETROUTE;
  req.nlh.nlmsg_flags = NLM_F_REQUEST | NLM_F_DUMP;
  req.nlh.nlmsg_seq   = 1;
  req.nlh.nlmsg_pid   = 0;
  req.rtm.rtm_family  = AF_INET;
  req.rtm.rtm_table   = RT_TABLE_MAIN;

  struct sockaddr_nl kernel;
  std::memset(&kernel, 0, sizeof(kernel));
  kernel.nl_family = AF_NETLINK;

  if (::sendto(sock.fd, &req, req.nlh.nlmsg_len, 0,
               reinterpret_cast<struct sockaddr*>(&kernel),
               sizeof(kernel)) < 0) {
    LogError(TAG) << "netlink sendto failed: " << std::strerror(errno);
    return "";
  }

  char buf[8192];
  std::string found_gw;

  while (found_gw.empty()) {
    ssize_t len = ::recv(sock.fd, buf, sizeof(buf), 0);
    if (len <= 0) break;

    for (struct nlmsghdr* nlh = reinterpret_cast<struct nlmsghdr*>(buf);
         NLMSG_OK(nlh, static_cast<unsigned int>(len));
         nlh = NLMSG_NEXT(nlh, len)) {

      if (nlh->nlmsg_type == NLMSG_DONE)  goto done;
      if (nlh->nlmsg_type == NLMSG_ERROR) { LogDebug(TAG) << "netlink error"; goto done; }
      if (nlh->nlmsg_type != RTM_NEWROUTE) continue;

      struct rtmsg* rtm = reinterpret_cast<struct rtmsg*>(NLMSG_DATA(nlh));
      if (rtm->rtm_family  != AF_INET)     continue;
      if (rtm->rtm_type    != RTN_UNICAST) continue;
      if (rtm->rtm_dst_len != 0)           continue;  // default route only

      int rta_len = RTM_PAYLOAD(nlh);
      struct in_addr gw_addr = {};
      unsigned int   oif     = 0;

      for (struct rtattr* rta = RTM_RTA(rtm);
           RTA_OK(rta, rta_len);
           rta = RTA_NEXT(rta, rta_len)) {
        if (rta->rta_type == RTA_GATEWAY && rta->rta_len == RTA_LENGTH(4))
          std::memcpy(&gw_addr, RTA_DATA(rta), 4);
        if (rta->rta_type == RTA_OIF && rta->rta_len == RTA_LENGTH(4))
          std::memcpy(&oif, RTA_DATA(rta), sizeof(oif));
      }

      if (gw_addr.s_addr == 0) continue;

      char gw_str[INET_ADDRSTRLEN];
      if (!::inet_ntop(AF_INET, &gw_addr, gw_str, sizeof(gw_str))) continue;

      if (oif == wifi_ifindex) {
        // WiFi-specific default route — best match.
        found_gw = gw_str;
        goto done;
      }
      // Store global default route as fallback if no WiFi-specific one exists.
      if (found_gw.empty()) found_gw = gw_str;
    }
  }

done:
  return found_gw;
}

struct IfSnapshot {
  std::string ipv4;
  std::string ipv6;
  std::string submask;
  std::string broadcast;
};

IfSnapshot GetIfSnapshot(const std::string& iface) {
  IfSnapshot snap;

  IfAddrsGuard ifa;
  if (::getifaddrs(&ifa.list) != 0) {
    LogError(TAG) << "getifaddrs failed: " << std::strerror(errno);
    return snap;
  }

  // IPv6 priority: 0=global unicast, 1=unique-local, 2=link-local.
  int best_ipv6_prio = 3;

  for (struct ifaddrs* p = ifa.list; p; p = p->ifa_next) {
    if (!p->ifa_addr) continue;
    if (std::strcmp(p->ifa_name, iface.c_str()) != 0) continue;

    const sa_family_t family = p->ifa_addr->sa_family;

    if (family == AF_INET && snap.ipv4.empty()) {
      char addr_str[INET_ADDRSTRLEN];
      const auto* sa = reinterpret_cast<const struct sockaddr_in*>(p->ifa_addr);
      if (::inet_ntop(AF_INET, &sa->sin_addr, addr_str, sizeof(addr_str)))
        snap.ipv4 = addr_str;

      if (p->ifa_netmask) {
        char mask_str[INET_ADDRSTRLEN];
        const auto* nm = reinterpret_cast<const struct sockaddr_in*>(p->ifa_netmask);
        if (::inet_ntop(AF_INET, &nm->sin_addr, mask_str, sizeof(mask_str)))
          snap.submask = mask_str;
      }

      if ((p->ifa_flags & IFF_BROADCAST) && p->ifa_broadaddr) {
        char bcast_str[INET_ADDRSTRLEN];
        const auto* ba = reinterpret_cast<const struct sockaddr_in*>(p->ifa_broadaddr);
        if (::inet_ntop(AF_INET, &ba->sin_addr, bcast_str, sizeof(bcast_str)))
          snap.broadcast = bcast_str;
      }

      // Fallback: compute broadcast from IP | ~mask.
      if (snap.broadcast.empty() && !snap.ipv4.empty() && p->ifa_netmask) {
        const auto* addr_sa = reinterpret_cast<const struct sockaddr_in*>(p->ifa_addr);
        const auto* mask_sa = reinterpret_cast<const struct sockaddr_in*>(p->ifa_netmask);
        struct in_addr bcast;
        bcast.s_addr = addr_sa->sin_addr.s_addr | ~mask_sa->sin_addr.s_addr;
        char bcast_str[INET_ADDRSTRLEN];
        if (::inet_ntop(AF_INET, &bcast, bcast_str, sizeof(bcast_str)))
          snap.broadcast = bcast_str;
      }
    }

    if (family == AF_INET6) {
      const auto* sa6 = reinterpret_cast<const struct sockaddr_in6*>(p->ifa_addr);
      const struct in6_addr* a6 = &sa6->sin6_addr;

      int prio;
      if (IN6_IS_ADDR_LINKLOCAL(a6)) {
        prio = 2;
      } else {
        const uint8_t b0 = reinterpret_cast<const uint8_t*>(a6)[0];
        prio = ((b0 & 0xFEu) == 0xFCu) ? 1 : 0;  // unique-local : global
      }

      if (prio < best_ipv6_prio) {
        char addr6_str[INET6_ADDRSTRLEN];
        if (::inet_ntop(AF_INET6, a6, addr6_str, sizeof(addr6_str))) {
          snap.ipv6      = addr6_str;
          best_ipv6_prio = prio;
        }
      }
    }
  }

  return snap;
}

}  // namespace

/*static*/ std::string NetworkInfo::FindWifiInterface() { return ::FindWifiInterface(); }
/*static*/ std::string NetworkInfo::GetSSID(const std::string& iface)    { return GetSSIDImpl(iface); }
/*static*/ std::string NetworkInfo::GetBSSID(const std::string& iface)   { return GetBSSIDImpl(iface); }
/*static*/ std::string NetworkInfo::GetGateway(const std::string& iface) { return GetGatewayImpl(iface); }

/*static*/
void NetworkInfo::Reply(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result,
    const std::string& value) {
  if (value.empty()) {
    result->Success(flutter::EncodableValue());
  } else {
    result->Success(flutter::EncodableValue(value));
  }
}

void NetworkInfo::GetWifiName(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string iface = FindWifiInterface();
  const std::string val   = iface.empty() ? "" : GetSSID(iface);
  LogInfo(TAG) << "GetWifiName: iface=" << (iface.empty() ? "(none)" : iface)
               << " ssid=" << (val.empty() ? "(null)" : val);
  Reply(std::move(result), val);
}

void NetworkInfo::GetWifiBSSID(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string iface = FindWifiInterface();
  const std::string val   = iface.empty() ? "" : GetBSSID(iface);
  LogInfo(TAG) << "GetWifiBSSID: iface=" << (iface.empty() ? "(none)" : iface)
               << " bssid=" << (val.empty() ? "(null)" : val);
  Reply(std::move(result), val);
}

void NetworkInfo::GetWifiIP(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string iface = FindWifiInterface();
  const std::string val   = iface.empty() ? "" : GetIfSnapshot(iface).ipv4;
  LogInfo(TAG) << "GetWifiIP: iface=" << (iface.empty() ? "(none)" : iface)
               << " ipv4=" << (val.empty() ? "(null)" : val);
  Reply(std::move(result), val);
}

void NetworkInfo::GetWifiIPv6(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string iface = FindWifiInterface();
  const std::string val   = iface.empty() ? "" : GetIfSnapshot(iface).ipv6;
  LogInfo(TAG) << "GetWifiIPv6: iface=" << (iface.empty() ? "(none)" : iface)
               << " ipv6=" << (val.empty() ? "(null)" : val);
  Reply(std::move(result), val);
}

void NetworkInfo::GetWifiSubmask(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string iface = FindWifiInterface();
  const std::string val   = iface.empty() ? "" : GetIfSnapshot(iface).submask;
  LogInfo(TAG) << "GetWifiSubmask: iface=" << (iface.empty() ? "(none)" : iface)
               << " submask=" << (val.empty() ? "(null)" : val);
  Reply(std::move(result), val);
}

void NetworkInfo::GetWifiBroadcast(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string iface = FindWifiInterface();
  const std::string val   = iface.empty() ? "" : GetIfSnapshot(iface).broadcast;
  LogInfo(TAG) << "GetWifiBroadcast: iface=" << (iface.empty() ? "(none)" : iface)
               << " broadcast=" << (val.empty() ? "(null)" : val);
  Reply(std::move(result), val);
}

void NetworkInfo::GetWifiGatewayIP(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string iface = FindWifiInterface();
  const std::string val   = iface.empty() ? "" : GetGateway(iface);
  LogInfo(TAG) << "GetWifiGatewayIP: iface=" << (iface.empty() ? "(none)" : iface)
               << " gateway=" << (val.empty() ? "(null)" : val);
  Reply(std::move(result), val);
}
