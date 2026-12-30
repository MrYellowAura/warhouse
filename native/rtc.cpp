#include <rtc/rtc.h>

#include <atomic>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

#include "warhouse_native.h"

namespace {

std::atomic<WhListener> listener{nullptr};
std::mutex lock;
// Data channel of each connection.
std::unordered_map<int, int> channels;

char* copy(const char* text, size_t size) {
  auto* out = static_cast<char*>(std::malloc(size + 1));
  if (out) {
    std::memcpy(out, text, size);
    out[size] = 0;
  }
  return out;
}

char* copy(const char* text) {
  return text ? copy(text, std::strlen(text)) : nullptr;
}

void report(int connection, int event, char* a = nullptr, char* b = nullptr) {
  if (auto call = listener.load()) {
    call(connection, event, a, b);
  } else {
    std::free(a);
    std::free(b);
  }
}

int ownerOf(void* pointer) {
  return static_cast<int>(reinterpret_cast<intptr_t>(pointer));
}

void useChannel(int connection, int channel) {
  {
    std::lock_guard<std::mutex> guard(lock);
    if (!channels.emplace(connection, channel).second) return;
  }
  rtcSetUserPointer(channel,
                    reinterpret_cast<void*>(static_cast<intptr_t>(connection)));
  rtcSetClosedCallback(
      channel, [](int, void* p) { report(ownerOf(p), WH_CLOSED); });
  rtcSetErrorCallback(channel, [](int, const char*, void* p) {
    report(ownerOf(p), WH_CLOSED);
  });
  rtcSetMessageCallback(channel, [](int, const char* m, int size, void* p) {
    // Texts have a negative size and end with a zero. Binary is not for us.
    if (size < 0) report(ownerOf(p), WH_MESSAGE, copy(m));
  });
  // Last, because it is called at once if the channel is open already.
  rtcSetOpenCallback(channel,
                     [](int, void* p) { report(ownerOf(p), WH_OPEN); });
}

}  // namespace

WH_API void wh_rtc_listen(WhListener value) { listener = value; }

WH_API void wh_free(char* text) { std::free(text); }

WH_API int32_t wh_rtc_create(const char* servers) {
  static const bool quiet = [] {
    rtcInitLogger(RTC_LOG_NONE, nullptr);
    return true;
  }();
  (void)quiet;
  std::vector<std::string> lines;
  std::string all = servers ? servers : "";
  for (size_t at = 0; at < all.size();) {
    auto end = all.find('\n', at);
    if (end == std::string::npos) end = all.size();
    if (end > at) lines.push_back(all.substr(at, end - at));
    at = end + 1;
  }
  std::vector<const char*> urls;
  for (const auto& line : lines) urls.push_back(line.c_str());
  rtcConfiguration config{};
  config.iceServers = urls.data();
  config.iceServersCount = static_cast<int>(urls.size());
  config.disableAutoNegotiation = true;
  const int pc = rtcCreatePeerConnection(&config);
  if (pc < 0) return -1;
  rtcSetUserPointer(pc, nullptr);
  rtcSetLocalDescriptionCallback(
      pc, [](int id, const char* sdp, const char* type, void*) {
        report(id, WH_DESCRIPTION, copy(sdp), copy(type));
      });
  rtcSetLocalCandidateCallback(
      pc, [](int id, const char* candidate, const char* mid, void*) {
        report(id, WH_CANDIDATE, copy(candidate), copy(mid));
      });
  rtcSetStateChangeCallback(pc, [](int id, rtcState state, void*) {
    if (state == RTC_FAILED || state == RTC_CLOSED) report(id, WH_CLOSED);
  });
  rtcSetDataChannelCallback(
      pc, [](int id, int channel, void*) { useChannel(id, channel); });
  return pc;
}

WH_API int32_t wh_rtc_offer(int32_t pc, const char* label) {
  const int channel = rtcCreateDataChannel(pc, label);
  if (channel < 0) return -1;
  useChannel(pc, channel);
  return rtcSetLocalDescription(pc, "offer") < 0 ? -1 : 0;
}

WH_API int32_t wh_rtc_accept(int32_t pc, const char* sdp, const char* type) {
  if (rtcSetRemoteDescription(pc, sdp, type) < 0) return -1;
  if (std::strcmp(type, "offer") != 0) return 0;
  return rtcSetLocalDescription(pc, "answer") < 0 ? -1 : 0;
}

WH_API int32_t wh_rtc_add_candidate(int32_t pc, const char* candidate,
                                    const char* mid) {
  return rtcAddRemoteCandidate(pc, candidate, mid) < 0 ? -1 : 0;
}

WH_API int32_t wh_rtc_send(int32_t pc, const char* text) {
  int channel;
  {
    std::lock_guard<std::mutex> guard(lock);
    const auto found = channels.find(pc);
    if (found == channels.end()) return -1;
    channel = found->second;
  }
  return rtcSendMessage(channel, text, -1) < 0 ? -1 : 0;
}

WH_API void wh_rtc_close(int32_t pc) {
  int channel = -1;
  {
    std::lock_guard<std::mutex> guard(lock);
    const auto found = channels.find(pc);
    if (found != channels.end()) {
      channel = found->second;
      channels.erase(found);
    }
  }
  if (channel >= 0) rtcDeleteDataChannel(channel);
  rtcDeletePeerConnection(pc);
}
