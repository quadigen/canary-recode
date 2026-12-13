#include "kine_netx.h"
#include "kine_dynlib.h"

#include <atomic>
#include <chrono>
#include <cstring>
#include <deque>
#include <mutex>
#include <string>
#include <vector>

#if __has_include(<rtc/rtc.h>)
#include <rtc/rtc.h>
#define KINE_HAVE_RTC_HEADERS 1
#else
#define KINE_HAVE_RTC_HEADERS 0
#endif

#if KINE_HAVE_RTC_HEADERS

namespace {

struct DataChannelApi {
    bool loaded = false;
    void (*InitLogger)(rtcLogLevel, rtcLogCallbackFunc) = nullptr;
    void (*SetUserPointer)(int, void *) = nullptr;
    int (*CreatePeerConnection)(const rtcConfiguration *) = nullptr;
    int (*ClosePeerConnection)(int) = nullptr;
    int (*DeletePeerConnection)(int) = nullptr;
    int (*SetStateChangeCallback)(int, rtcStateChangeCallbackFunc) = nullptr;
    int (*SetGatheringStateChangeCallback)(int, rtcGatheringStateCallbackFunc) = nullptr;
    int (*SetDataChannelCallback)(int, rtcDataChannelCallbackFunc) = nullptr;
    int (*SetRemoteDescription)(int, const char *, const char *) = nullptr;
    int (*SetLocalDescription)(int, const char *) = nullptr;
    int (*GetLocalDescription)(int, char *, int) = nullptr;
    int (*CreateDataChannelEx)(int, const char *, const rtcDataChannelInit *) = nullptr;
    int (*DeleteDataChannel)(int) = nullptr;
    int (*SetOpenCallback)(int, rtcOpenCallbackFunc) = nullptr;
    int (*SetClosedCallback)(int, rtcClosedCallbackFunc) = nullptr;
    int (*SetMessageCallback)(int, rtcMessageCallbackFunc) = nullptr;
    int (*SendMessage)(int, const char *, int) = nullptr;
    int (*GetBufferedAmount)(int) = nullptr;
};

DataChannelApi g_rtc;
std::once_flag g_rtc_once;

void load_datachannel() {
    void *module = kine_dynlib::open_first({
#ifdef _WIN32
        "datachannel.dll", "libdatachannel.dll",
#elif defined(__APPLE__)
        "libdatachannel.dylib", "libdatachannel.0.dylib", "/opt/homebrew/lib/libdatachannel.dylib",
        "/usr/local/lib/libdatachannel.dylib",
#else
        "libdatachannel.so", "libdatachannel.so.0.24", "libdatachannel.so.0.23",
        "libdatachannel.so.0.22",
#endif
    });
    if (!module)
        return;
    using kine_dynlib::bind;
    bool ok = true;
    ok &= bind(module, g_rtc.InitLogger, "rtcInitLogger");
    ok &= bind(module, g_rtc.SetUserPointer, "rtcSetUserPointer");
    ok &= bind(module, g_rtc.CreatePeerConnection, "rtcCreatePeerConnection");
    ok &= bind(module, g_rtc.ClosePeerConnection, "rtcClosePeerConnection");
    ok &= bind(module, g_rtc.DeletePeerConnection, "rtcDeletePeerConnection");
    ok &= bind(module, g_rtc.SetStateChangeCallback, "rtcSetStateChangeCallback");
    ok &= bind(module, g_rtc.SetGatheringStateChangeCallback, "rtcSetGatheringStateChangeCallback");
    ok &= bind(module, g_rtc.SetDataChannelCallback, "rtcSetDataChannelCallback");
    ok &= bind(module, g_rtc.SetRemoteDescription, "rtcSetRemoteDescription");
    ok &= bind(module, g_rtc.SetLocalDescription, "rtcSetLocalDescription");
    ok &= bind(module, g_rtc.GetLocalDescription, "rtcGetLocalDescription");
    ok &= bind(module, g_rtc.CreateDataChannelEx, "rtcCreateDataChannelEx");
    ok &= bind(module, g_rtc.DeleteDataChannel, "rtcDeleteDataChannel");
    ok &= bind(module, g_rtc.SetOpenCallback, "rtcSetOpenCallback");
    ok &= bind(module, g_rtc.SetClosedCallback, "rtcSetClosedCallback");
    ok &= bind(module, g_rtc.SetMessageCallback, "rtcSetMessageCallback");
    ok &= bind(module, g_rtc.SendMessage, "rtcSendMessage");
    ok &= bind(module, g_rtc.GetBufferedAmount, "rtcGetBufferedAmount");
    if (ok)
        g_rtc.InitLogger(RTC_LOG_NONE, nullptr);
    g_rtc.loaded = ok;
}

bool datachannel() {
    std::call_once(g_rtc_once, load_datachannel);
    return g_rtc.loaded;
}

constexpr size_t kMaxQueuedMessages = 1024;
constexpr int kMaxMessageSize = 256 * 1024;

}

struct KineRtcPeer {
    int pc = -1;
    std::atomic<int> dc{-1};
    std::atomic<bool> gathered{false};
    std::atomic<bool> open{false};
    std::atomic<bool> failed{false};
    std::atomic<bool> destroyed{false};
    std::mutex mutex;
    std::deque<std::vector<uint8_t>> inbox;
};

static std::mutex g_retired_mutex;
static std::vector<std::pair<KineRtcPeer *, std::chrono::steady_clock::time_point>> g_retired_peers;

static void sweep_retired_peers() {
    std::vector<KineRtcPeer *> ready;
    {
        std::lock_guard<std::mutex> lock(g_retired_mutex);
        auto now = std::chrono::steady_clock::now();
        for (auto it = g_retired_peers.begin(); it != g_retired_peers.end();) {
            if (now - it->second >= std::chrono::seconds(2)) {
                ready.push_back(it->first);
                it = g_retired_peers.erase(it);
            } else {
                ++it;
            }
        }
    }
    for (auto *peer : ready)
        delete peer;
}

static void attach_channel(KineRtcPeer *peer, int dc);

static void on_state(int, rtcState state, void *user) {
    auto *peer = static_cast<KineRtcPeer *>(user);
    if (peer && !peer->destroyed && (state == RTC_FAILED || state == RTC_CLOSED || state == RTC_DISCONNECTED))
        peer->failed = true;
}

static void on_gathering(int, rtcGatheringState state, void *user) {
    auto *peer = static_cast<KineRtcPeer *>(user);
    if (peer && !peer->destroyed && state == RTC_GATHERING_COMPLETE)
        peer->gathered = true;
}

static void on_open(int, void *user) {
    if (auto *peer = static_cast<KineRtcPeer *>(user); peer && !peer->destroyed)
        peer->open = true;
}

static void on_closed(int, void *user) {
    if (auto *peer = static_cast<KineRtcPeer *>(user); peer && !peer->destroyed) {
        peer->open = false;
        peer->failed = true;
    }
}

static void on_message(int, const char *message, int size, void *user) {
    auto *peer = static_cast<KineRtcPeer *>(user);
    if (!peer || !message || size <= 0 || size > kMaxMessageSize)
        return;
    std::lock_guard<std::mutex> lock(peer->mutex);
    if (peer->destroyed)
        return;
    if (peer->inbox.size() >= kMaxQueuedMessages)
        peer->inbox.pop_front();
    auto *bytes = reinterpret_cast<const uint8_t *>(message);
    peer->inbox.emplace_back(bytes, bytes + size);
}

static void on_channel(int, int dc, void *user) {
    auto *peer = static_cast<KineRtcPeer *>(user);
    if (!peer || peer->destroyed) {
        if (peer)
            g_rtc.DeleteDataChannel(dc);
        return;
    }
    int expected = -1;
    if (!peer->dc.compare_exchange_strong(expected, dc)) {
        g_rtc.DeleteDataChannel(dc);
        return;
    }
    attach_channel(peer, dc);
    peer->open = true;
}

static void attach_channel(KineRtcPeer *peer, int dc) {
    g_rtc.SetUserPointer(dc, peer);
    g_rtc.SetOpenCallback(dc, on_open);
    g_rtc.SetClosedCallback(dc, on_closed);
    g_rtc.SetMessageCallback(dc, on_message);
}

static std::vector<std::string> split_servers(const char *text) {
    std::vector<std::string> servers;
    if (!text)
        return servers;
    std::string current;
    for (const char *p = text;; ++p) {
        if (*p == ',' || *p == ';' || *p == '\n' || *p == '\0') {
            size_t start = current.find_first_not_of(" \t\r");
            size_t end = current.find_last_not_of(" \t\r");
            if (start != std::string::npos)
                servers.push_back(current.substr(start, end - start + 1));
            current.clear();
            if (*p == '\0')
                break;
        } else {
            current.push_back(*p);
        }
    }
    return servers;
}

extern "C" bool Kine_Rtc_Available(void) { return datachannel(); }

extern "C" KineRtcPeer *Kine_Rtc_Create(const char *ice_servers, bool offerer) {
    if (!datachannel())
        return nullptr;
    auto servers = split_servers(ice_servers);
    std::vector<const char *> pointers;
    for (auto &server : servers)
        pointers.push_back(server.c_str());
    rtcConfiguration config{};
    config.iceServers = pointers.empty() ? nullptr : pointers.data();
    config.iceServersCount = static_cast<int>(pointers.size());
    config.maxMessageSize = kMaxMessageSize;
    auto *peer = new KineRtcPeer;
    peer->pc = g_rtc.CreatePeerConnection(&config);
    if (peer->pc < 0) {
        delete peer;
        return nullptr;
    }
    g_rtc.SetUserPointer(peer->pc, peer);
    g_rtc.SetStateChangeCallback(peer->pc, on_state);
    g_rtc.SetGatheringStateChangeCallback(peer->pc, on_gathering);
    g_rtc.SetDataChannelCallback(peer->pc, on_channel);
    if (offerer) {
        rtcDataChannelInit init{};
        init.reliability.unordered = true;
        init.reliability.unreliable = true;
        init.reliability.maxRetransmits = 0;
        const int dc = g_rtc.CreateDataChannelEx(peer->pc, "kinemium-unreliable", &init);
        if (dc < 0) {
            Kine_Rtc_Destroy(peer);
            return nullptr;
        }
        peer->dc = dc;
        attach_channel(peer, dc);
        g_rtc.SetLocalDescription(peer->pc, "offer");
    }
    return peer;
}

extern "C" void Kine_Rtc_Destroy(KineRtcPeer *peer) {
    if (!peer)
        return;
    peer->destroyed = true;
    {
        std::lock_guard<std::mutex> lock(peer->mutex);
        peer->inbox.clear();
    }
    const int dc = peer->dc.exchange(-1);
    if (dc >= 0)
        g_rtc.DeleteDataChannel(dc);
    if (peer->pc >= 0) {
        g_rtc.ClosePeerConnection(peer->pc);
        g_rtc.DeletePeerConnection(peer->pc);
    }
    {
        std::lock_guard<std::mutex> lock(g_retired_mutex);
        g_retired_peers.emplace_back(peer, std::chrono::steady_clock::now());
    }
    sweep_retired_peers();
}

extern "C" int32_t Kine_Rtc_SetRemote(KineRtcPeer *peer, const char *sdp, const char *type) {
    if (!peer || !sdp || !type)
        return -1;
    return g_rtc.SetRemoteDescription(peer->pc, sdp, type) == RTC_ERR_SUCCESS ? 1 : -1;
}

extern "C" int32_t Kine_Rtc_LocalDescription(KineRtcPeer *peer, char *out, int32_t capacity) {
    if (!peer)
        return -1;
    if (!peer->gathered)
        return 0;
    const int size = g_rtc.GetLocalDescription(peer->pc, nullptr, 0);
    if (size <= 0)
        return 0;
    if (!out)
        return size;
    if (capacity < size)
        return -size;
    const int written = g_rtc.GetLocalDescription(peer->pc, out, capacity);
    return written > 0 ? static_cast<int32_t>(std::strlen(out)) : -1;
}

extern "C" int32_t Kine_Rtc_State(KineRtcPeer *peer) {
    if (!peer || peer->failed)
        return 2;
    return peer->open ? 1 : 0;
}

extern "C" bool Kine_Rtc_Send(KineRtcPeer *peer, const uint8_t *data, int32_t size) {
    if (!peer || !peer->open || peer->failed || !data || size <= 0 || size > kMaxMessageSize)
        return false;
    const int dc = peer->dc.load();
    if (dc < 0)
        return false;
    return g_rtc.SendMessage(dc, reinterpret_cast<const char *>(data), size) >= 0;
}

extern "C" int32_t Kine_Rtc_Buffered(KineRtcPeer *peer) {
    if (!peer)
        return 0;
    const int dc = peer->dc.load();
    return dc >= 0 ? g_rtc.GetBufferedAmount(dc) : 0;
}

extern "C" int32_t Kine_Rtc_MessageSize(KineRtcPeer *peer) {
    sweep_retired_peers();
    if (!peer)
        return 0;
    std::lock_guard<std::mutex> lock(peer->mutex);
    return peer->inbox.empty() ? 0 : static_cast<int32_t>(peer->inbox.front().size());
}

extern "C" int32_t Kine_Rtc_Receive(KineRtcPeer *peer, uint8_t *out, int32_t capacity) {
    if (!peer || !out)
        return -1;
    std::lock_guard<std::mutex> lock(peer->mutex);
    if (peer->inbox.empty())
        return 0;
    auto &front = peer->inbox.front();
    if (capacity < static_cast<int32_t>(front.size()))
        return -1;
    std::memcpy(out, front.data(), front.size());
    const auto size = static_cast<int32_t>(front.size());
    peer->inbox.pop_front();
    return size;
}

#else

extern "C" bool Kine_Rtc_Available(void) { return false; }
extern "C" KineRtcPeer *Kine_Rtc_Create(const char *, bool) { return nullptr; }
extern "C" void Kine_Rtc_Destroy(KineRtcPeer *) {}
extern "C" int32_t Kine_Rtc_SetRemote(KineRtcPeer *, const char *, const char *) { return -1; }
extern "C" int32_t Kine_Rtc_LocalDescription(KineRtcPeer *, char *, int32_t) { return -1; }
extern "C" int32_t Kine_Rtc_State(KineRtcPeer *) { return 2; }
extern "C" bool Kine_Rtc_Send(KineRtcPeer *, const uint8_t *, int32_t) { return false; }
extern "C" int32_t Kine_Rtc_Buffered(KineRtcPeer *) { return 0; }
extern "C" int32_t Kine_Rtc_MessageSize(KineRtcPeer *) { return 0; }
extern "C" int32_t Kine_Rtc_Receive(KineRtcPeer *, uint8_t *, int32_t) { return -1; }

#endif
