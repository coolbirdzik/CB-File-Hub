#include "bridge.h"

#include <winsock2.h>
#include <ws2tcpip.h>

#include "common.h"

namespace cbvr {

Bridge::~Bridge() { Close(); }

bool Bridge::Connect(int port, const std::string& token) {
  WSADATA data;
  if (WSAStartup(MAKEWORD(2, 2), &data) != 0) return false;
  SOCKET s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if (s == INVALID_SOCKET) return false;
  sockaddr_in address{};
  address.sin_family = AF_INET;
  address.sin_port = htons(static_cast<u_short>(port));
  address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  if (connect(s, reinterpret_cast<sockaddr*>(&address), sizeof(address)) != 0) {
    Log("bridge: connect to %d failed: %d", port, WSAGetLastError());
    closesocket(s);
    return false;
  }
  BOOL no_delay = TRUE;
  setsockopt(s, IPPROTO_TCP, TCP_NODELAY, reinterpret_cast<const char*>(&no_delay),
             sizeof(no_delay));
  u_long non_blocking = 1;
  ioctlsocket(s, FIONBIO, &non_blocking);
  socket_ = s;
  Send("hello\t" + token);
  return true;
}

void Bridge::Send(const std::string& line) {
  if (socket_ == kInvalid) return;
  const std::string data = line + "\n";
  size_t sent = 0;
  while (sent < data.size()) {
    const int n = send(static_cast<SOCKET>(socket_), data.data() + sent,
                       static_cast<int>(data.size() - sent), 0);
    if (n > 0) {
      sent += static_cast<size_t>(n);
    } else if (WSAGetLastError() == WSAEWOULDBLOCK) {
      Sleep(1);  // small lines on loopback: the buffer frees up at once
    } else {
      Close();
      return;
    }
  }
}

bool Bridge::Receive(std::vector<std::string>* lines) {
  if (socket_ == kInvalid) return false;
  char buffer[4096];
  for (;;) {
    const int n = recv(static_cast<SOCKET>(socket_), buffer, sizeof(buffer), 0);
    if (n > 0) {
      pending_.append(buffer, static_cast<size_t>(n));
      continue;
    }
    if (n == 0 || WSAGetLastError() != WSAEWOULDBLOCK) {
      Close();
      return false;
    }
    break;
  }
  size_t newline;
  while ((newline = pending_.find('\n')) != std::string::npos) {
    std::string line = pending_.substr(0, newline);
    if (!line.empty() && line.back() == '\r') line.pop_back();
    lines->push_back(line);
    pending_.erase(0, newline + 1);
  }
  return true;
}

void Bridge::Close() {
  if (socket_ != kInvalid) {
    closesocket(static_cast<SOCKET>(socket_));
    socket_ = kInvalid;
    WSACleanup();
  }
}

std::vector<std::string> SplitFields(const std::string& line) {
  std::vector<std::string> fields;
  size_t start = 0;
  for (;;) {
    const size_t tab = line.find('\t', start);
    fields.push_back(line.substr(start, tab - start));
    if (tab == std::string::npos) break;
    start = tab + 1;
  }
  return fields;
}

}  // namespace cbvr
