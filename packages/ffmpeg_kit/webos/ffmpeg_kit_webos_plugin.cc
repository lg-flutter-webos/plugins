// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// ffmpeg_kit_webos native plugin.
// Provides media metadata inspection, thumbnail/frame extraction, and
// transcoding operations using the FFmpeg 6.x libraries present at
// /usr/lib/ on webOS TV.
//
// Threading model:
//   All FFmpeg work runs on a per-session background std::thread.
//   Results and progress events are posted to Dart via EventChannel.
//   Sessions are keyed by an incrementing int64 sessionId.

#include "include/ffmpeg_kit_webos/ffmpeg_kit_webos_plugin.h"

#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter/standard_method_codec.h>

#include <cerrno>
#include <cstdio>
#include <sys/stat.h>
#include <sys/utsname.h>
#include <glib.h>

#include <atomic>
#include <cstdlib>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <sstream>
#include <stdexcept>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

extern "C" {
#include "ffmpeg_include/libavutil/avutil.h"
#include "ffmpeg_include/libavcodec/avcodec.h"
#include "ffmpeg_include/libavformat/avformat.h"
#include "ffmpeg_include/libswscale/swscale.h"
#include "ffmpeg_include/libswresample/swresample.h"
}

// ── FFmpeg version query functions (not in our minimal headers) ───────────────
extern "C" {
  unsigned avformat_version(void);
  unsigned avcodec_version(void);
  unsigned avutil_version(void);
  unsigned swscale_version(void);
}

#include "log.h"

namespace {

static constexpr char TAG[]              = "FfmpegKitWebosPlugin::";
static constexpr char kMethodChannel[]   = "webos/ffmpeg_kit";
static constexpr char kEventChannel[]    = "webos/ffmpeg_kit/events";

// ── Method names ──────────────────────────────────────────────────────────────
static constexpr char kGetMediaInfo[]    = "getMediaInformation";
static constexpr char kGetThumbnail[]    = "getThumbnail";
static constexpr char kExtractAudio[]    = "extractAudio";
static constexpr char kExtractFrame[]    = "extractFrame";
static constexpr char kTranscode[]       = "transcode";
static constexpr char kCancel[]          = "cancel";
static constexpr char kGetVersion[]      = "getFFmpegVersion";
static constexpr char kGetPlatformVer[]  = "getPlatformVersion";

// ── EncodableMap helpers (same pattern as all other webOS plugins) ────────────
template <typename T>
bool GetValue(const flutter::EncodableMap* m, const char* key, T& out) {
  if (!m) return false;
  auto it = m->find(flutter::EncodableValue(key));
  if (it == m->end() || it->second.IsNull()) return false;
  if (auto* v = std::get_if<T>(&it->second)) { out = *v; return true; }
  return false;
}

template <typename T>
T RequireArg(const flutter::EncodableMap* m, const char* key) {
  T val{};
  if (!GetValue(m, key, val))
    throw std::invalid_argument(std::string("missing required arg: ") + key);
  return val;
}

// ── Safe avformat_find_stream_info wrapper ────────────────────────────────────
static int safe_find_stream_info(AVFormatContext* fc) {
  if (!fc) return -1;

  const unsigned int nb = fmtctx_nb_streams(fc);

  AVDictionary** opts = nullptr;
  if (nb > 0) {
    opts = static_cast<AVDictionary**>(
        calloc(nb, sizeof(AVDictionary*)));
    if (opts) {
      for (unsigned int i = 0; i < nb; ++i) {
        av_dict_set(&opts[i], "codec_id", "0", 0);
      }
    }
  }

  LogInfo(TAG) << "INSTR safe_find_stream_info: before avformat_find_stream_info"
               << " fc=" << (void*)fc << " nb_streams=" << nb;

  const int ret = avformat_find_stream_info(fc, opts);

  LogInfo(TAG) << "INSTR safe_find_stream_info: after avformat_find_stream_info ret=" << ret;

  if (opts) {
    for (unsigned int i = 0; i < nb; ++i) {
      if (opts[i]) av_dict_free(&opts[i]);
    }
    free(opts);
  }

  return ret;
}

// ── Session state ─────────────────────────────────────────────────────────────
struct Session {
  int64_t           id;
  std::thread       thread;
  std::atomic<bool> cancel_requested{false};
};

// ── Plugin class ──────────────────────────────────────────────────────────────
class FfmpegKitWebosPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrar* registrar);
  FfmpegKitWebosPlugin() = default;
  ~FfmpegKitWebosPlugin() override;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleGetMediaInformation(
      const flutter::EncodableMap* args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleGetThumbnail(
      const flutter::EncodableMap* args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleExtractAudio(
      const flutter::EncodableMap* args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleExtractFrame(
      const flutter::EncodableMap* args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleTranscode(
      const flutter::EncodableMap* args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void PostEvent(flutter::EncodableMap payload);

  void PostComplete(int64_t session_id, bool success,
                    const std::string& error = "");

  int64_t NextSessionId();

  static std::string ValidatePath(const std::string& path,
                                  const char* arg_name);

  static flutter::EncodableMap BuildMediaInfo(AVFormatContext* fmt_ctx,
                                              const std::string& path);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>>  event_channel_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>     event_sink_;

  std::mutex                                  sessions_mutex_;
  std::unordered_map<int64_t, Session*>       sessions_;
  std::atomic<int64_t>                        next_id_{1};

  // ── Platform-thread marshalling ───────────────────────────────────────────
  // GLib main context captured on the platform thread at plugin registration.
  // All MethodResult::Success/Error calls must happen on this thread.
  // Pattern is identical to audioplayers/video_player/webos_image_texture.
  GMainContext* g_main_context_ = nullptr;

  // Post any callable to the GLib platform thread via an idle source.
  // Safe to call from any std::thread. The callable runs on the next
  // GLib main loop iteration, which is guaranteed to be the platform thread.
  template <typename F>
  void PostToMainThread(F fn) {
    struct Ctx { F f; };
    auto* ctx = new Ctx{std::move(fn)};
    GSource* src = g_idle_source_new();
    g_source_set_callback(src, [](gpointer data) -> gboolean {
      auto* c = static_cast<Ctx*>(data);
      c->f();
      delete c;
      return G_SOURCE_REMOVE;
    }, ctx, nullptr);
    g_source_attach(src, g_main_context_);
    g_source_unref(src);
  }
};

// ── Registration ─────────────────────────────────────────────────────────────
void FfmpegKitWebosPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrar* registrar) {

  // ── INSTR: plugin init ─────────────────────────────────────────────────────
  LogInfo(TAG) << "INSTR PLUGIN_INIT: FfmpegKitWebosPlugin RegisterWithRegistrar";
  LogInfo(TAG) << "INSTR SIZEOF: sizeof(AVPacket)=" << sizeof(AVPacket)
               << " sizeof(AVFrame)=" << sizeof(AVFrame);
  {
    unsigned fmtv = avformat_version();
    unsigned codv = avcodec_version();
    unsigned utlv = avutil_version();
    unsigned swsv = swscale_version();
    LogInfo(TAG) << "INSTR VERSIONS:"
                 << " avformat=" << ((fmtv >> 16) & 0xFF) << "." << ((fmtv >> 8) & 0xFF) << "." << (fmtv & 0xFF)
                 << " avcodec="  << ((codv >> 16) & 0xFF) << "." << ((codv >> 8) & 0xFF) << "." << (codv & 0xFF)
                 << " avutil="   << ((utlv >> 16) & 0xFF) << "." << ((utlv >> 8) & 0xFF) << "." << (utlv & 0xFF)
                 << " swscale="  << ((swsv >> 16) & 0xFF) << "." << ((swsv >> 8) & 0xFF) << "." << (swsv & 0xFF);
  }
  // ──────────────────────────────────────────────────────────────────────────

  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), kMethodChannel,
          &flutter::StandardMethodCodec::GetInstance());

  auto event_channel =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          registrar->messenger(), kEventChannel,
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<FfmpegKitWebosPlugin>();

  channel->SetMethodCallHandler(
      [p = plugin.get()](const auto& call, auto result) {
        p->HandleMethodCall(call, std::move(result));
      });

  event_channel->SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
          [p = plugin.get()](const flutter::EncodableValue*,
              std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& sink)
              -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
            p->event_sink_ = std::move(sink);
            return nullptr;
          },
          [p = plugin.get()](const flutter::EncodableValue*)
              -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
            p->event_sink_.reset();
            return nullptr;
          }));

  plugin->channel_       = std::move(channel);
  plugin->event_channel_ = std::move(event_channel);

  av_log_set_level(AV_LOG_QUIET);

  // Capture the platform thread's GLib context for PostToMainThread().
  // Must be done here — RegisterWithRegistrar() runs on the platform thread.
  plugin->g_main_context_ = g_main_context_ref_thread_default();
  LogInfo(TAG) << "INSTR PLUGIN_INIT: g_main_context captured="
               << (void*)plugin->g_main_context_;

  registrar->AddPlugin(std::move(plugin));

  LogInfo(TAG) << "INSTR PLUGIN_INIT: RegisterWithRegistrar done";
}

FfmpegKitWebosPlugin::~FfmpegKitWebosPlugin() {
  std::lock_guard<std::mutex> lock(sessions_mutex_);
  for (auto& [id, sess] : sessions_) {
    sess->cancel_requested.store(true);
    if (sess->thread.joinable()) sess->thread.join();
    delete sess;
  }
  sessions_.clear();
  if (g_main_context_) {
    g_main_context_unref(g_main_context_);
    g_main_context_ = nullptr;
  }
}

int64_t FfmpegKitWebosPlugin::NextSessionId() {
  return next_id_.fetch_add(1, std::memory_order_relaxed);
}

void FfmpegKitWebosPlugin::PostEvent(flutter::EncodableMap payload) {
  if (event_sink_) {
    event_sink_->Success(flutter::EncodableValue(std::move(payload)));
  }
}

void FfmpegKitWebosPlugin::PostComplete(int64_t session_id, bool success,
                                        const std::string& error) {
  flutter::EncodableMap ev;
  ev[flutter::EncodableValue("type")]      = flutter::EncodableValue("complete");
  ev[flutter::EncodableValue("sessionId")] = flutter::EncodableValue(session_id);
  ev[flutter::EncodableValue("success")]   = flutter::EncodableValue(success);
  if (!error.empty())
    ev[flutter::EncodableValue("error")] = flutter::EncodableValue(error);
  PostEvent(std::move(ev));
}

std::string FfmpegKitWebosPlugin::ValidatePath(const std::string& path,
                                               const char* arg_name) {
  if (path.empty())
    throw std::invalid_argument(std::string(arg_name) + " is empty");
  if (path.find('\0') != std::string::npos ||
      path.find("..") != std::string::npos)
    throw std::invalid_argument(std::string(arg_name) + " contains invalid characters");
  return path;
}

flutter::EncodableMap FfmpegKitWebosPlugin::BuildMediaInfo(
    AVFormatContext* fc, const std::string& path) {
  flutter::EncodableMap info;

  auto dict_to_map = [](AVDictionary* d) -> flutter::EncodableMap {
    flutter::EncodableMap m;
    if (!d) return m;
    AVDictionaryEntry* e = nullptr;
    while ((e = av_dict_get(d, "", e, AV_DICT_IGNORE_SUFFIX)))
      m[flutter::EncodableValue(e->key)] = flutter::EncodableValue(e->value);
    return m;
  };

  auto unpack_rational = [](int64_t packed, int* num, int* den) {
    *num = (int)(packed >> 32);
    *den = (int)(uint32_t)(packed & 0xFFFFFFFF);
  };

  // Format-level fields — all via safe accessor functions.
  LogInfo(TAG) << "BuildMediaInfo: reading duration";
  const int64_t duration  = fmtctx_duration(fc);
  LogInfo(TAG) << "BuildMediaInfo: duration=" << duration;
  const int64_t bit_rate  = fmtctx_bit_rate(fc);
  LogInfo(TAG) << "BuildMediaInfo: bit_rate=" << bit_rate;
  const int64_t start_time = fmtctx_start_time(fc);
  LogInfo(TAG) << "BuildMediaInfo: start_time=" << start_time;

  info[flutter::EncodableValue("filename")]  = flutter::EncodableValue(path);
  LogInfo(TAG) << "BuildMediaInfo: reading iformat_name";
  const char* iformat_name = fmtctx_iformat_name(fc);
  LogInfo(TAG) << "BuildMediaInfo: iformat_name=" << (iformat_name ? iformat_name : "(null)");
  info[flutter::EncodableValue("format")]    =
      flutter::EncodableValue(std::string(iformat_name ? iformat_name : ""));
  info[flutter::EncodableValue("duration")]  =
      flutter::EncodableValue(duration != AV_NOPTS_VALUE
          ? std::to_string(duration / AV_TIME_BASE) : "");
  info[flutter::EncodableValue("bitrate")]   =
      flutter::EncodableValue(bit_rate > 0
          ? std::to_string(bit_rate) : "");
  info[flutter::EncodableValue("size")]      =
      flutter::EncodableValue(std::to_string(
          (duration != AV_NOPTS_VALUE && bit_rate > 0)
              ? (bit_rate / 8) * (duration / AV_TIME_BASE) : 0LL));
  info[flutter::EncodableValue("startTime")] =
      flutter::EncodableValue(start_time != AV_NOPTS_VALUE
          ? std::to_string(start_time / AV_TIME_BASE) : "");
  LogInfo(TAG) << "BuildMediaInfo: reading metadata";
  AVDictionary* fmt_meta = fmtctx_metadata(fc);
  LogInfo(TAG) << "BuildMediaInfo: metadata ptr=" << (void*)fmt_meta;
  info[flutter::EncodableValue("tags")]      =
      flutter::EncodableValue(dict_to_map(fmt_meta));
  LogInfo(TAG) << "BuildMediaInfo: metadata done";

  // Streams
  flutter::EncodableList streams;
  LogInfo(TAG) << "BuildMediaInfo: reading nb_streams";
  unsigned int nb = fmtctx_nb_streams(fc);
  LogInfo(TAG) << "BuildMediaInfo: nb_streams=" << nb;
  for (unsigned int i = 0; i < nb; ++i) {
    AVStream* st = fmtctx_stream(fc, i);
    if (!st) { LogWarn(TAG) << "stream " << i << " null"; continue; }
    LogInfo(TAG) << "BuildMediaInfo: stream " << i << " ptr=" << (void*)st;
    AVCodecParameters* par = avstream_codecpar(st);
    if (!par) { LogWarn(TAG) << "codecpar " << i << " null"; continue; }
    LogInfo(TAG) << "BuildMediaInfo: stream " << i << " codecpar ok par=" << (void*)par;
    const enum AVMediaType par_codec_type = codecpar_codec_type(par);
    LogInfo(TAG) << "BuildMediaInfo: stream " << i << " codec_type=" << (int)par_codec_type;

    flutter::EncodableMap s;
    s[flutter::EncodableValue("index")]  = flutter::EncodableValue((int)i);
    LogInfo(TAG) << "BuildMediaInfo: stream " << i << " reading type string";
    const char* type_str = av_get_media_type_string(par_codec_type);
    LogInfo(TAG) << "BuildMediaInfo: stream " << i << " type=" << (type_str ? type_str : "(null)");
    s[flutter::EncodableValue("type")]   = flutter::EncodableValue(std::string(type_str ? type_str : ""));
    LogInfo(TAG) << "BuildMediaInfo: stream " << i << " reading codec name";
    const char* codec_name = avcodec_get_name(codecpar_codec_id(par));
    LogInfo(TAG) << "BuildMediaInfo: stream " << i << " codec=" << (codec_name ? codec_name : "(null)");
    s[flutter::EncodableValue("codec")]  = flutter::EncodableValue(std::string(codec_name ? codec_name : "unknown"));
    LogInfo(TAG) << "BuildMediaInfo: stream " << i << " reading bitrate";
    const int64_t par_bitrate = codecpar_bit_rate(par);
    LogInfo(TAG) << "BuildMediaInfo: stream " << i << " bitrate=" << par_bitrate;
    s[flutter::EncodableValue("bitrate")] =
        flutter::EncodableValue(par_bitrate > 0
            ? std::to_string(par_bitrate) : "");

    LogInfo(TAG) << "BuildMediaInfo: stream " << i << " checking video";
    if (par_codec_type == AVMEDIA_TYPE_VIDEO) {
      s[flutter::EncodableValue("width")]  = flutter::EncodableValue(codecpar_width(par));
      s[flutter::EncodableValue("height")] = flutter::EncodableValue(codecpar_height(par));
      int num, den;
      const int64_t afr = avstream_avg_frame_rate_packed(st);
      unpack_rational(afr, &num, &den);
      if (den > 0) {
        std::ostringstream ss;
        ss << (double)num / den;
        s[flutter::EncodableValue("avgFrameRate")] =
            flutter::EncodableValue(ss.str());
      }
      const int64_t rfr = avstream_r_frame_rate_packed(st);
      unpack_rational(rfr, &num, &den);
      if (den > 0) {
        std::ostringstream ss; ss << num << "/" << den;
        s[flutter::EncodableValue("realFrameRate")] =
            flutter::EncodableValue(ss.str());
      }
      const int64_t dar = avstream_display_aspect_ratio_packed(st);
      unpack_rational(dar, &num, &den);
      if (den > 0) {
        std::ostringstream ss; ss << num << ":" << den;
        s[flutter::EncodableValue("displayAspectRatio")] =
            flutter::EncodableValue(ss.str());
      }
    }
    if (par_codec_type == AVMEDIA_TYPE_AUDIO) {
      s[flutter::EncodableValue("sampleRate")] =
          flutter::EncodableValue(std::to_string(codecpar_sample_rate(par)));
      s[flutter::EncodableValue("channels")]   =
          flutter::EncodableValue(codecpar_channels(par));
      const char* fmt_name = av_get_sample_fmt_name(
          (AVSampleFormat)codecpar_format(par));
      s[flutter::EncodableValue("sampleFmt")]  =
          flutter::EncodableValue(std::string(fmt_name ? fmt_name : ""));
    }

    const int64_t st_dur = avstream_duration(st);
    const int64_t tb     = avstream_time_base_packed(st);
    int tb_num, tb_den; int dummy; (void)dummy;
    {int n,d; int64_t p=tb; n=(int)(p>>32); d=(int)(uint32_t)(p&0xFFFFFFFF); tb_num=n; tb_den=d;}
    if (st_dur != AV_NOPTS_VALUE && tb_den > 0) {
      double dur_sec = st_dur * ((double)tb_num / tb_den);
      std::ostringstream ss; ss << dur_sec;
      s[flutter::EncodableValue("duration")] = flutter::EncodableValue(ss.str());
    }
    s[flutter::EncodableValue("tags")] =
        flutter::EncodableValue(dict_to_map(avstream_metadata(st)));
    streams.push_back(flutter::EncodableValue(s));
  }
  info[flutter::EncodableValue("streams")] = flutter::EncodableValue(streams);

  // Chapters
  flutter::EncodableList chapters;
  unsigned int nch = fmtctx_nb_chapters(fc);
  for (unsigned int i = 0; i < nch; ++i) {
    AVChapter* ch = fmtctx_chapter(fc, i);
    if (!ch) continue;
    flutter::EncodableMap c;
    c[flutter::EncodableValue("id")]    =
        flutter::EncodableValue((int64_t)avchapter_id(ch));
    c[flutter::EncodableValue("start")] =
        flutter::EncodableValue(avchapter_start(ch));
    c[flutter::EncodableValue("end")]   =
        flutter::EncodableValue(avchapter_end(ch));
    const int64_t ctb = avchapter_time_base_packed(ch);
    int cn, cd;
    cn = (int)(ctb >> 32); cd = (int)(uint32_t)(ctb & 0xFFFFFFFF);
    if (cd > 0) {
      double ts = (double)cn / cd;
      double ss = avchapter_start(ch) * ts;
      double es = avchapter_end(ch)   * ts;
      std::ostringstream sss, ess;
      sss << ss; ess << es;
      c[flutter::EncodableValue("startTime")] = flutter::EncodableValue(sss.str());
      c[flutter::EncodableValue("endTime")]   = flutter::EncodableValue(ess.str());
    }
    c[flutter::EncodableValue("tags")] =
        flutter::EncodableValue(dict_to_map(avchapter_metadata(ch)));
    chapters.push_back(flutter::EncodableValue(c));
  }
  info[flutter::EncodableValue("chapters")] = flutter::EncodableValue(chapters);

  return info;
}

// ── Method dispatch ───────────────────────────────────────────────────────────
void FfmpegKitWebosPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  const std::string& method = call.method_name();
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());

  // ── INSTR: method channel entry ────────────────────────────────────────────
  LogInfo(TAG) << "INSTR METHOD_RECV: method=" << method
               << " args_present=" << (args ? "yes" : "no");
  // ──────────────────────────────────────────────────────────────────────────

  try {
    if (method == kGetPlatformVer) {
      struct utsname u{};
      uname(&u);
      result->Success(flutter::EncodableValue(
          std::string("webOS Linux ") + u.release));
      return;
    }
    if (method == kGetVersion) {
      result->Success(flutter::EncodableValue(std::string("FFmpeg 6.x (webOS)")));
      return;
    }
    if (method == "probeOffsets") {
      std::string probe_path;
      GetValue(args, "path", probe_path);
      if (probe_path.empty()) probe_path = "/tmp/ffmpeg_test.wav";
      AVFormatContext* fc = nullptr;
      if (avformat_open_input(&fc, probe_path.c_str(), nullptr, nullptr) == 0) {
        safe_find_stream_info(fc);
        flutter::EncodableMap offsets;
        const char* base = reinterpret_cast<const char*>(fc);

        LogInfo(TAG) << "PROBE: scanning AVFormatContext i64 offsets 32-300";
        for (int off = 32; off <= 300; off += 8) {
          int64_t v; __builtin_memcpy(&v, base + off, 8);
          if (v != 0 && v != -1 && v > -0x100000000LL && v < 0x100000000LL) {
            LogInfo(TAG) << "PROBE fmtctx i64[" << off << "]=" << v;
          }
          offsets[flutter::EncodableValue("fi" + std::to_string(off))] =
              flutter::EncodableValue(v);
        }

        LogInfo(TAG) << "PROBE: scanning AVFormatContext u32 offsets 32-300";
        for (int off = 32; off <= 300; off += 4) {
          uint32_t v; __builtin_memcpy(&v, base + off, 4);
          LogInfo(TAG) << "PROBE fmtctx u32[" << off << "]=" << v;
          offsets[flutter::EncodableValue("fu" + std::to_string(off))] =
              flutter::EncodableValue((int64_t)v);
        }

        unsigned int nb_streams_raw;
        __builtin_memcpy(&nb_streams_raw, base + 24, 4);
        LogInfo(TAG) << "PROBE: nb_streams at offset 24 = " << nb_streams_raw;
        offsets[flutter::EncodableValue("nb_streams_24")] =
            flutter::EncodableValue((int64_t)nb_streams_raw);

        if (nb_streams_raw >= 1 && nb_streams_raw <= 64) {
          void* streams_ptr; __builtin_memcpy(&streams_ptr, base + 28, 4);
          LogInfo(TAG) << "PROBE: streams[] ptr at offset 28 = " << streams_ptr;
          if (streams_ptr) {
            void* st0; __builtin_memcpy(&st0, streams_ptr, 4);
            LogInfo(TAG) << "PROBE: streams[0] = " << st0;
            offsets[flutter::EncodableValue("stream0_ptr")] =
                flutter::EncodableValue((int64_t)(intptr_t)st0);

            if (st0) {
              const char* sb = reinterpret_cast<const char*>(st0);

              LogInfo(TAG) << "PROBE: scanning AVStream[0] u32 offsets 0-220";
              for (int off = 0; off <= 220; off += 4) {
                uint32_t v; __builtin_memcpy(&v, sb + off, 4);
                if (v != 0)
                  LogInfo(TAG) << "PROBE stream u32[" << off << "]=" << v;
                offsets[flutter::EncodableValue("su" + std::to_string(off))] =
                    flutter::EncodableValue((int64_t)v);
              }

              LogInfo(TAG) << "PROBE: scanning AVStream[0] i64 offsets 16-220";
              for (int off = 16; off <= 220; off += 8) {
                int64_t v; __builtin_memcpy(&v, sb + off, 8);
                if (v != 0 && v != -1)
                  LogInfo(TAG) << "PROBE stream i64[" << off << "]=" << v;
                offsets[flutter::EncodableValue("si" + std::to_string(off))] =
                    flutter::EncodableValue(v);
              }

              LogInfo(TAG) << "PROBE: scanning for codecpar (ptr) in AVStream 160-220";
              for (int off = 160; off <= 220; off += 4) {
                void* ptr; __builtin_memcpy(&ptr, sb + off, 4);
                uintptr_t addr = (uintptr_t)ptr;
                if (addr > 0x80000000U && addr < 0xf8000000U) {
                  const char* pb = reinterpret_cast<const char*>(ptr);
                  int ct; __builtin_memcpy(&ct, pb, 4);
                  int sr; __builtin_memcpy(&sr, pb + 104, 4);
                  LogInfo(TAG) << "PROBE: stream["<< off << "]=" << ptr
                               << " codec_type@0=" << ct
                               << " sample_rate@104=" << sr;
                  offsets[flutter::EncodableValue("cp" + std::to_string(off))] =
                      flutter::EncodableValue((int64_t)(intptr_t)ptr);
                  offsets[flutter::EncodableValue("cp" + std::to_string(off) + "_ct")] =
                      flutter::EncodableValue((int64_t)ct);
                  offsets[flutter::EncodableValue("cp" + std::to_string(off) + "_sr")] =
                      flutter::EncodableValue((int64_t)sr);
                }
              }
            }
          }
        }

        avformat_close_input(&fc);
        result->Success(flutter::EncodableValue(offsets));
      } else {
        result->Error("PROBE_FAILED", "cannot open: " + probe_path);
      }
      return;
    }
    if (method == kCancel) {
      int64_t sid = 0;
      GetValue(args, "sessionId", sid);
      std::lock_guard<std::mutex> lock(sessions_mutex_);
      auto it = sessions_.find(sid);
      if (it != sessions_.end())
        it->second->cancel_requested.store(true);
      result->Success();
      return;
    }
    if (method == kGetMediaInfo)   { HandleGetMediaInformation(args, std::move(result)); return; }
    if (method == kGetThumbnail)   { HandleGetThumbnail(args,         std::move(result)); return; }
    if (method == kExtractAudio)   { HandleExtractAudio(args,         std::move(result)); return; }
    if (method == kExtractFrame)   { HandleExtractFrame(args,         std::move(result)); return; }
    if (method == kTranscode)      { HandleTranscode(args,            std::move(result)); return; }
    result->NotImplemented();
  } catch (const std::invalid_argument& e) {
    LogError(TAG) << "invalid argument: " << e.what();
    result->Error("INVALID_ARGUMENT", e.what());
  }
}

// ── getMediaInformation ───────────────────────────────────────────────────────
void FfmpegKitWebosPlugin::HandleGetMediaInformation(
    const flutter::EncodableMap* args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  std::string path = ValidatePath(RequireArg<std::string>(args, "path"), "path");
  int64_t sid = NextSessionId();

  // ── INSTR: file validation ─────────────────────────────────────────────────
  {
    struct stat st{};
    int rc = ::stat(path.c_str(), &st);
    LogInfo(TAG) << "INSTR FILE_VALIDATE getMediaInfo: sid=" << sid
                 << " path=" << path
                 << " stat_rc=" << rc
                 << " size=" << (rc == 0 ? (long long)st.st_size : -1LL);
  }
  // ──────────────────────────────────────────────────────────────────────────

  auto shared_result =
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(
          std::move(result));

  auto* sess = new Session{sid};
  {
    std::lock_guard<std::mutex> lock(sessions_mutex_);
    sessions_[sid] = sess;
  }

  sess->thread = std::thread([this, sess, path, sid, shared_result]() {
    LogInfo(TAG) << "INSTR THREAD_START getMediaInfo: sid=" << sid;

    AVFormatContext* fc = nullptr;

    // ── CHECKPOINT_1 ──────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP1 before avformat_open_input: sid=" << sid
                 << " path=" << path;
    int open_ret = avformat_open_input(&fc, path.c_str(), nullptr, nullptr);
    // ── CHECKPOINT_2 ──────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP2 after avformat_open_input: sid=" << sid
                 << " ret=" << open_ret << " fc=" << (void*)fc;

    if (open_ret != 0) {
      LogInfo(TAG) << "INSTR RESULT_ERROR getMediaInfo: sid=" << sid << " OPEN_FAILED";
      PostToMainThread([shared_result, path]() {
        shared_result->Error("OPEN_FAILED", "Cannot open: " + path);
      });
      PostComplete(sid, false, "open failed");
      std::lock_guard<std::mutex> lock(sessions_mutex_);
      sessions_.erase(sid);
      delete sess;
      LogInfo(TAG) << "INSTR THREAD_END getMediaInfo: sid=" << sid << " open_failed";
      return;
    }

    // ── CHECKPOINT_3 (safe_find_stream_info logs CP3 internally) ─────────────
    int fsi_ret = safe_find_stream_info(fc);
    LogInfo(TAG) << "INSTR CP3 after safe_find_stream_info: sid=" << sid
                 << " ret=" << fsi_ret;

    if (fsi_ret < 0) {
      avformat_close_input(&fc);
      LogInfo(TAG) << "INSTR RESULT_ERROR getMediaInfo: sid=" << sid << " STREAM_INFO_FAILED";
      PostToMainThread([shared_result, path]() {
        shared_result->Error("STREAM_INFO_FAILED", "Cannot read stream info: " + path);
      });
      PostComplete(sid, false, "stream info failed");
      std::lock_guard<std::mutex> lock(sessions_mutex_);
      sessions_.erase(sid);
      delete sess;
      LogInfo(TAG) << "INSTR THREAD_END getMediaInfo: sid=" << sid << " fsi_failed";
      return;
    }

    flutter::EncodableMap info = BuildMediaInfo(fc, path);
    LogInfo(TAG) << "INSTR FC_CLOSE getMediaInfo: sid=" << sid << " fc=" << (void*)fc;
    avformat_close_input(&fc);
    LogInfo(TAG) << "INSTR FC_CLOSED getMediaInfo: sid=" << sid;

    info[flutter::EncodableValue("sessionId")] =
        flutter::EncodableValue(sid);
    LogInfo(TAG) << "INSTR RESULT_SUCCESS getMediaInfo: sid=" << sid;
    PostToMainThread([shared_result, info = std::move(info)]() mutable {
      shared_result->Success(flutter::EncodableValue(info));
    });
    PostComplete(sid, true);

    std::lock_guard<std::mutex> lock(sessions_mutex_);
    sessions_.erase(sid);
    delete sess;
    LogInfo(TAG) << "INSTR THREAD_END getMediaInfo: sid=" << sid << " success";
  });

  sess->thread.detach();
}

// ── getThumbnail ──────────────────────────────────────────────────────────────
void FfmpegKitWebosPlugin::HandleGetThumbnail(
    const flutter::EncodableMap* args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  std::string src  = ValidatePath(RequireArg<std::string>(args, "path"), "path");
  std::string dest = ValidatePath(RequireArg<std::string>(args, "outputPath"), "outputPath");
  int width  = 320;
  int height = 180;
  double time_secs = 0.0;
  GetValue(args, "width",        width);
  GetValue(args, "height",       height);
  GetValue(args, "timeSecs",     time_secs);

  if (width <= 0 || width > 7680 || height <= 0 || height > 4320)
    throw std::invalid_argument("invalid thumbnail dimensions");

  int64_t sid = NextSessionId();

  // ── INSTR: file validation ─────────────────────────────────────────────────
  {
    struct stat st{};
    int rc = ::stat(src.c_str(), &st);
    LogInfo(TAG) << "INSTR FILE_VALIDATE getThumbnail: sid=" << sid
                 << " src=" << src
                 << " dest=" << dest
                 << " w=" << width << " h=" << height
                 << " t=" << time_secs
                 << " stat_rc=" << rc
                 << " size=" << (rc == 0 ? (long long)st.st_size : -1LL);
  }
  // ──────────────────────────────────────────────────────────────────────────

  auto shared_result =
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(
          std::move(result));

  auto* sess = new Session{sid};
  {
    std::lock_guard<std::mutex> lock(sessions_mutex_);
    sessions_[sid] = sess;
  }

  sess->thread = std::thread([this, sess, src, dest, width, height,
                              time_secs, sid, shared_result]() {
    LogInfo(TAG) << "INSTR THREAD_START getThumbnail: sid=" << sid;

    AVFormatContext* fc = nullptr;
    AVCodecContext*  cc = nullptr;
    SwsContext*      sc = nullptr;
    AVFrame*         frame     = nullptr;
    AVFrame*         rgb_frame = nullptr;
    AVPacket*        pkt       = nullptr;

    auto cleanup = [&]() {
      if (pkt) {
        LogInfo(TAG) << "INSTR PKT_FREE getThumbnail: sid=" << sid << " pkt=" << (void*)pkt;
        av_packet_free(&pkt);
      }
      if (rgb_frame) {
        LogInfo(TAG) << "INSTR FRAME_FREE rgb getThumbnail: sid=" << sid;
        av_frame_free(&rgb_frame);
      }
      if (frame) {
        LogInfo(TAG) << "INSTR FRAME_FREE getThumbnail: sid=" << sid;
        av_frame_free(&frame);
      }
      if (sc) {
        LogInfo(TAG) << "INSTR SWS_FREE getThumbnail: sid=" << sid;
        sws_freeContext(sc);
      }
      if (cc) {
        LogInfo(TAG) << "INSTR CC_FREE getThumbnail: sid=" << sid << " cc=" << (void*)cc;
        avcodec_free_context(&cc);
      }
      if (fc) {
        LogInfo(TAG) << "INSTR FC_FREE getThumbnail: sid=" << sid << " fc=" << (void*)fc;
        avformat_close_input(&fc);
      }
    };

    auto fail = [&](const std::string& msg) {
      LogError(TAG) << "INSTR FAIL getThumbnail: sid=" << sid << " msg=" << msg;
      cleanup();
      LogInfo(TAG) << "INSTR RESULT_ERROR getThumbnail: sid=" << sid;
      PostToMainThread([shared_result, msg]() {
        shared_result->Error("THUMBNAIL_FAILED", msg);
      });
      PostComplete(sid, false, msg);
      std::lock_guard<std::mutex> lock(sessions_mutex_);
      sessions_.erase(sid);
      delete sess;
    };

    // ── CHECKPOINT_1 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP1 before avformat_open_input: sid=" << sid
                 << " src=" << src;
    int open_ret = avformat_open_input(&fc, src.c_str(), nullptr, nullptr);
    // ── CHECKPOINT_2 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP2 after avformat_open_input: sid=" << sid
                 << " ret=" << open_ret << " fc=" << (void*)fc;

    if (open_ret != 0) {
      return fail("cannot open: " + src);
    }

    // safe_find_stream_info logs CP3 internally
    int fsi_ret = safe_find_stream_info(fc);
    // ── CHECKPOINT_3 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP3 after safe_find_stream_info: sid=" << sid
                 << " ret=" << fsi_ret;

    if (fsi_ret < 0) {
      return fail("stream info failed");
    }

    int vsi = -1;
    const AVCodec* dec = nullptr;

    // ── CHECKPOINT_4 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP4 before av_find_best_stream: sid=" << sid
                 << " fc=" << (void*)fc;
    vsi = av_find_best_stream(fc, AVMEDIA_TYPE_VIDEO, -1, -1, &dec, 0);
    LogInfo(TAG) << "INSTR CP4 after av_find_best_stream: sid=" << sid
                 << " vsi=" << vsi << " dec=" << (void*)dec
                 << " dec_name=" << (dec && dec->name ? dec->name : "null");

    if (vsi < 0 || !dec) return fail("no video stream");

    LogInfo(TAG) << "INSTR CC_ALLOC before avcodec_alloc_context3: sid=" << sid
                 << " dec=" << (void*)dec;
    cc = avcodec_alloc_context3(dec);
    LogInfo(TAG) << "INSTR CC_ALLOC after avcodec_alloc_context3: sid=" << sid
                 << " cc=" << (void*)cc;
    if (!cc) return fail("alloc codec context failed");

    {
      AVStream* vst = fmtctx_stream(fc, (unsigned int)vsi);
      AVCodecParameters* par = vst ? avstream_codecpar(vst) : nullptr;
      LogInfo(TAG) << "INSTR PARAMS_TO_CTX: sid=" << sid
                   << " vst=" << (void*)vst << " par=" << (void*)par;
      avcodec_parameters_to_context(cc, par);
    }

    // ── CHECKPOINT_5 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP5 before avcodec_open2: sid=" << sid
                 << " cc=" << (void*)cc << " dec=" << (void*)dec;
    int open2_ret = avcodec_open2(cc, dec, nullptr);
    LogInfo(TAG) << "INSTR CP5 after avcodec_open2: sid=" << sid
                 << " ret=" << open2_ret;
    if (open2_ret < 0) return fail("open codec failed");

    if (time_secs > 0.0) {
      int64_t ts = static_cast<int64_t>(time_secs * AV_TIME_BASE);
      LogInfo(TAG) << "INSTR SEEK: sid=" << sid << " ts=" << ts;
      av_seek_frame(fc, -1, ts, AVSEEK_FLAG_BACKWARD);
      avcodec_flush_buffers(cc);
      LogInfo(TAG) << "INSTR SEEK done: sid=" << sid;
    }

    LogInfo(TAG) << "INSTR FRAME_ALLOC before: sid=" << sid;
    frame     = av_frame_alloc();
    rgb_frame = av_frame_alloc();
    LogInfo(TAG) << "INSTR PKT_ALLOC before: sid=" << sid;
    pkt       = av_packet_alloc();
    LogInfo(TAG) << "INSTR ALLOC done: sid=" << sid
                 << " frame=" << (void*)frame
                 << " rgb_frame=" << (void*)rgb_frame
                 << " pkt=" << (void*)pkt;
    if (!frame || !rgb_frame || !pkt) return fail("alloc frame/pkt failed");

    // ── Evidence-based fix ────────────────────────────────────────────────────
    // Proven by TV logs (2026-10-24):
    //   CODECPAR: width=640  height=334  format=0  (pixel format not in container)
    //   CODECCTX: width=0    height=0    pix_fmt=0 (zero before first frame)
    //   sws_getContext(0,0,...) → sc=0 → failure
    //
    // For H.264 the pixel format is only known after the first decode.
    // AVFrame.format/width/height are set by the decoder on avcodec_receive_frame.
    // Solution: move sws_getContext + buffer allocation inside the decode loop,
    // executed once on the first successfully decoded frame.
    // ─────────────────────────────────────────────────────────────────────────
    std::vector<uint8_t> buf;  // sized on first decoded frame

    bool got_frame = false;
    int read_count = 0;
    while (!sess->cancel_requested.load()) {
      // ── CHECKPOINT_6 ───────────────────────────────────────────────────────
      LogInfo(TAG) << "INSTR CP6 before av_read_frame: sid=" << sid
                   << " iter=" << read_count << " pkt=" << (void*)pkt;
      int rf_ret = av_read_frame(fc, pkt);
      // ── CHECKPOINT_6 result ────────────────────────────────────────────────
      LogInfo(TAG) << "INSTR CP6 after av_read_frame: sid=" << sid
                   << " iter=" << read_count << " ret=" << rf_ret;

      if (rf_ret < 0) break;

      // Log all packet fields immediately after av_read_frame succeeds
      LogInfo(TAG) << "INSTR PKT_FIELDS: sid=" << sid
                   << " iter=" << read_count
                   << " stream_index=" << pkt->stream_index
                   << " pts=" << pkt->pts
                   << " dts=" << pkt->dts
                   << " duration=" << pkt->duration
                   << " size=" << pkt->size
                   << " flags=" << pkt->flags
                   << " data=" << (void*)pkt->data;

      ++read_count;

      if (pkt->stream_index != vsi) {
        LogInfo(TAG) << "INSTR PKT_SKIP: sid=" << sid
                     << " stream_index=" << pkt->stream_index
                     << " vsi=" << vsi;
        av_packet_unref(pkt);
        continue;
      }

      // ── CHECKPOINT_7 ───────────────────────────────────────────────────────
      LogInfo(TAG) << "INSTR CP7 before avcodec_send_packet: sid=" << sid
                   << " cc=" << (void*)cc << " pkt=" << (void*)pkt
                   << " pkt.size=" << pkt->size
                   << " pkt.data=" << (void*)pkt->data;
      int sp_ret = avcodec_send_packet(cc, pkt);
      // ── CHECKPOINT_7 result ────────────────────────────────────────────────
      LogInfo(TAG) << "INSTR CP7 after avcodec_send_packet: sid=" << sid
                   << " ret=" << sp_ret;

      if (sp_ret < 0) { av_packet_unref(pkt); continue; }
      av_packet_unref(pkt);

      // ── CHECKPOINT_8 ───────────────────────────────────────────────────────
      LogInfo(TAG) << "INSTR CP8 before avcodec_receive_frame: sid=" << sid
                   << " cc=" << (void*)cc << " frame=" << (void*)frame;
      int rf2_ret = avcodec_receive_frame(cc, frame);
      // ── CHECKPOINT_8 result ────────────────────────────────────────────────
      LogInfo(TAG) << "INSTR CP8 after avcodec_receive_frame: sid=" << sid
                   << " ret=" << rf2_ret;

      if (rf2_ret == 0) {
        // Log decoded frame dimensions — these are the authoritative values.
        LogInfo(TAG) << "INSTR FRAME_DECODED: sid=" << sid
                     << " frame->width=" << frame->width
                     << " frame->height=" << frame->height
                     << " frame->format=" << frame->format;

        // Log the actual data pointers and first bytes to detect null/zero planes.
        LogInfo(TAG) << "INSTR FRAME_PLANES: sid=" << sid
                     << " data[0]=" << (void*)frame->data[0]
                     << " data[1]=" << (void*)frame->data[1]
                     << " data[2]=" << (void*)frame->data[2]
                     << " linesize[0]=" << frame->linesize[0]
                     << " linesize[1]=" << frame->linesize[1]
                     << " linesize[2]=" << frame->linesize[2];
        if (frame->data[0]) {
          // Log first 4 bytes of Y plane — should be non-zero for a real frame.
          unsigned char b0 = ((unsigned char*)frame->data[0])[0];
          unsigned char b1 = ((unsigned char*)frame->data[0])[1];
          unsigned char b2 = ((unsigned char*)frame->data[0])[2];
          unsigned char b3 = ((unsigned char*)frame->data[0])[3];
          LogInfo(TAG) << "INSTR FRAME_Y_BYTES: sid=" << sid
                       << " Y[0]=" << (int)b0
                       << " Y[1]=" << (int)b1
                       << " Y[2]=" << (int)b2
                       << " Y[3]=" << (int)b3;
        }

        // Build the scaler from the decoded frame.
        // frame->format is the actual AVPixelFormat assigned by the decoder —
        // the only reliable source for H.264 and similar codecs.
        LogInfo(TAG) << "INSTR SWS before sws_getContext: sid=" << sid
                     << " src_w=" << frame->width
                     << " src_h=" << frame->height
                     << " src_fmt=" << frame->format
                     << " dst_w=" << width << " dst_h=" << height;
        sc = sws_getContext(
            frame->width, frame->height,
            static_cast<AVPixelFormat>(frame->format),
            width, height, AV_PIX_FMT_RGB24,
            SWS_BILINEAR, nullptr, nullptr, nullptr);
        LogInfo(TAG) << "INSTR SWS after sws_getContext: sid=" << sid
                     << " sc=" << (void*)sc;
        if (!sc) {
          av_frame_unref(frame);
          cleanup();
          return fail("sws_getContext failed");
        }

        // Allocate the output RGB buffer now that dimensions are confirmed.
        int buf_size = av_image_get_buffer_size(AV_PIX_FMT_RGB24, width, height, 1);
        LogInfo(TAG) << "INSTR IMAGE_BUF: sid=" << sid << " buf_size=" << buf_size;
        if (buf_size <= 0) {
          av_frame_unref(frame);
          cleanup();
          return fail("image buffer size error");
        }
        buf.resize(static_cast<size_t>(buf_size));
        av_image_fill_arrays(rgb_frame->data, rgb_frame->linesize,
                             buf.data(), AV_PIX_FMT_RGB24, width, height, 1);

        LogInfo(TAG) << "INSTR SWS_SCALE before: sid=" << sid
                     << " sc=" << (void*)sc
                     << " src_h=" << frame->height;
        sws_scale(sc,
                  (const uint8_t* const*)frame->data, frame->linesize,
                  0, frame->height,
                  rgb_frame->data, rgb_frame->linesize);
        LogInfo(TAG) << "INSTR SWS_SCALE after: sid=" << sid;
        got_frame = true;
        av_frame_unref(frame);
        break;
      }
    }

    LogInfo(TAG) << "INSTR LOOP_END getThumbnail: sid=" << sid
                 << " got_frame=" << got_frame
                 << " read_count=" << read_count;

    if (!got_frame) { cleanup(); return fail("no frame decoded"); }

    // ── Write raw RGB24 bytes to the requested output path ────────────────────
    LogInfo(TAG) << "INSTR THUMB_SAVE before: sid=" << sid
                 << " dest=" << dest << " buf_size=" << buf.size();
    {
      FILE* fp = fopen(dest.c_str(), "wb");
      LogInfo(TAG) << "INSTR THUMB_OPEN: sid=" << sid
                   << " path=" << dest
                   << " fp=" << (void*)fp
                   << " errno=" << (fp ? 0 : errno);
      if (fp) {
        size_t written = fwrite(buf.data(), 1, buf.size(), fp);
        LogInfo(TAG) << "INSTR THUMB_WRITE: sid=" << sid
                     << " requested=" << buf.size()
                     << " written=" << written;
        int close_rc = fclose(fp);
        LogInfo(TAG) << "INSTR THUMB_CLOSE: sid=" << sid << " rc=" << close_rc;
        // Verify the file was actually written.
        struct stat st{};
        int stat_rc = ::stat(dest.c_str(), &st);
        LogInfo(TAG) << "INSTR THUMB_VERIFY: sid=" << sid
                     << " stat_rc=" << stat_rc
                     << " size=" << (stat_rc == 0 ? (long long)st.st_size : -1LL);
      }
    }

    flutter::EncodableMap out;
    out[flutter::EncodableValue("sessionId")] = flutter::EncodableValue(sid);
    out[flutter::EncodableValue("width")]     = flutter::EncodableValue(width);
    out[flutter::EncodableValue("height")]    = flutter::EncodableValue(height);
    out[flutter::EncodableValue("outputPath")] =
        flutter::EncodableValue(dest);
    out[flutter::EncodableValue("bytes")] =
        flutter::EncodableValue(std::vector<uint8_t>(buf.begin(), buf.end()));

    LogInfo(TAG) << "INSTR THUMB_SAVE after: sid=" << sid;

    cleanup();
    LogInfo(TAG) << "INSTR RESULT_SUCCESS getThumbnail: sid=" << sid;
    PostToMainThread([shared_result, out = std::move(out)]() mutable {
      shared_result->Success(flutter::EncodableValue(out));
    });
    PostComplete(sid, true);
    std::lock_guard<std::mutex> lock(sessions_mutex_);
    sessions_.erase(sid);
    delete sess;
    LogInfo(TAG) << "INSTR THREAD_END getThumbnail: sid=" << sid << " success";
  });

  sess->thread.detach();
}

// ── extractAudio ──────────────────────────────────────────────────────────────
void FfmpegKitWebosPlugin::HandleExtractAudio(
    const flutter::EncodableMap* args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  std::string src  = ValidatePath(RequireArg<std::string>(args, "path"), "path");
  std::string dest = ValidatePath(RequireArg<std::string>(args, "outputPath"), "outputPath");
  int64_t sid = NextSessionId();

  // ── INSTR: file validation ─────────────────────────────────────────────────
  {
    struct stat st{};
    int rc = ::stat(src.c_str(), &st);
    LogInfo(TAG) << "INSTR FILE_VALIDATE extractAudio: sid=" << sid
                 << " src=" << src << " dest=" << dest
                 << " stat_rc=" << rc
                 << " size=" << (rc == 0 ? (long long)st.st_size : -1LL);
  }
  // ──────────────────────────────────────────────────────────────────────────

  auto shared_result =
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(
          std::move(result));
  auto* sess = new Session{sid};
  {
    std::lock_guard<std::mutex> lock(sessions_mutex_);
    sessions_[sid] = sess;
  }

  sess->thread = std::thread([this, sess, src, dest, sid, shared_result]() {
    LogInfo(TAG) << "INSTR THREAD_START extractAudio: sid=" << sid;

    AVFormatContext* in_ctx  = nullptr;
    AVFormatContext* out_ctx = nullptr;
    LogInfo(TAG) << "INSTR PKT_ALLOC extractAudio: sid=" << sid;
    AVPacket* pkt = av_packet_alloc();
    LogInfo(TAG) << "INSTR PKT_ALLOC done extractAudio: sid=" << sid
                 << " pkt=" << (void*)pkt;

    auto cleanup = [&]() {
      if (pkt) {
        LogInfo(TAG) << "INSTR PKT_FREE extractAudio: sid=" << sid;
        av_packet_free(&pkt);
      }
      if (out_ctx) {
        LogInfo(TAG) << "INSTR OUT_CTX_FREE extractAudio: sid=" << sid;
        av_write_trailer(out_ctx);
        avformat_free_context(out_ctx);
      }
      if (in_ctx) {
        LogInfo(TAG) << "INSTR IN_CTX_FREE extractAudio: sid=" << sid;
        avformat_close_input(&in_ctx);
      }
    };
    auto fail = [&](const std::string& msg) {
      LogError(TAG) << "INSTR FAIL extractAudio: sid=" << sid << " msg=" << msg;
      cleanup();
      LogInfo(TAG) << "INSTR RESULT_ERROR extractAudio: sid=" << sid;
      PostToMainThread([shared_result, msg]() {
        shared_result->Error("EXTRACT_AUDIO_FAILED", msg);
      });
      PostComplete(sid, false, msg);
      std::lock_guard<std::mutex> lk(sessions_mutex_);
      sessions_.erase(sid);
      delete sess;
    };

    // ── CHECKPOINT_1 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP1 before avformat_open_input extractAudio: sid=" << sid
                 << " src=" << src;
    int open_ret = avformat_open_input(&in_ctx, src.c_str(), nullptr, nullptr);
    // ── CHECKPOINT_2 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP2 after avformat_open_input extractAudio: sid=" << sid
                 << " ret=" << open_ret << " in_ctx=" << (void*)in_ctx;
    if (open_ret != 0)
      return fail("cannot open: " + src);

    int fsi_ret = safe_find_stream_info(in_ctx);
    // ── CHECKPOINT_3 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP3 after safe_find_stream_info extractAudio: sid=" << sid
                 << " ret=" << fsi_ret;
    if (fsi_ret < 0)
      return fail("stream info failed");

    const AVCodec* dec = nullptr;
    // ── CHECKPOINT_4 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP4 before av_find_best_stream extractAudio: sid=" << sid;
    int asi = av_find_best_stream(in_ctx, AVMEDIA_TYPE_AUDIO, -1, -1, &dec, 0);
    LogInfo(TAG) << "INSTR CP4 after av_find_best_stream extractAudio: sid=" << sid
                 << " asi=" << asi << " dec=" << (void*)dec;
    if (asi < 0) return fail("no audio stream");

    if (avformat_alloc_output_context2(&out_ctx, nullptr, nullptr,
                                       dest.c_str()) < 0)
      return fail("cannot create output context for: " + dest);
    LogInfo(TAG) << "INSTR OUT_CTX extractAudio: sid=" << sid
                 << " out_ctx=" << (void*)out_ctx;

    AVStream* out_st = avformat_new_stream(out_ctx, nullptr);
    if (!out_st) return fail("cannot add stream to output");

    avcodec_parameters_copy(avstream_codecpar(out_st),
                            avstream_codecpar(fmtctx_stream(in_ctx, (unsigned int)asi)));
    avstream_set_time_base(out_st,
                           avstream_time_base_packed(fmtctx_stream(in_ctx, (unsigned int)asi)));

    {
      AVIOContext* pb = nullptr;
      if (avio_open(&pb, dest.c_str(), AVIO_FLAG_WRITE) < 0)
        return fail("cannot open output file: " + dest);
      fmtctx_set_pb(out_ctx, pb);
    }

    if (avformat_write_header(out_ctx, nullptr) < 0)
      return fail("write header failed");

    int64_t packets = 0;
    int read_count  = 0;
    while (!sess->cancel_requested.load()) {
      // ── CHECKPOINT_6 ─────────────────────────────────────────────────────
      LogInfo(TAG) << "INSTR CP6 before av_read_frame extractAudio: sid=" << sid
                   << " iter=" << read_count;
      int rf_ret = av_read_frame(in_ctx, pkt);
      LogInfo(TAG) << "INSTR CP6 after av_read_frame extractAudio: sid=" << sid
                   << " iter=" << read_count << " ret=" << rf_ret;
      if (rf_ret < 0) break;

      LogInfo(TAG) << "INSTR PKT_FIELDS extractAudio: sid=" << sid
                   << " iter=" << read_count
                   << " stream_index=" << pkt->stream_index
                   << " pts=" << pkt->pts
                   << " dts=" << pkt->dts
                   << " duration=" << pkt->duration
                   << " size=" << pkt->size
                   << " flags=" << pkt->flags
                   << " data=" << (void*)pkt->data;

      ++read_count;
      if (pkt->stream_index != asi) { av_packet_unref(pkt); continue; }
      pkt->stream_index = 0;
      av_packet_unref(pkt);
      packets++;
    }

    LogInfo(TAG) << "INSTR LOOP_END extractAudio: sid=" << sid
                 << " packets=" << packets << " read_count=" << read_count;

    cleanup();

    flutter::EncodableMap out;
    out[flutter::EncodableValue("sessionId")]   = flutter::EncodableValue(sid);
    out[flutter::EncodableValue("outputPath")]  = flutter::EncodableValue(dest);
    out[flutter::EncodableValue("packets")]     = flutter::EncodableValue(packets);
    LogInfo(TAG) << "INSTR RESULT_SUCCESS extractAudio: sid=" << sid;
    PostToMainThread([shared_result, out = std::move(out)]() mutable {
      shared_result->Success(flutter::EncodableValue(out));
    });
    PostComplete(sid, true);
    std::lock_guard<std::mutex> lk(sessions_mutex_);
    sessions_.erase(sid);
    delete sess;
    LogInfo(TAG) << "INSTR THREAD_END extractAudio: sid=" << sid << " success";
  });

  sess->thread.detach();
}

// ── extractFrame ─────────────────────────────────────────────────────────────
void FfmpegKitWebosPlugin::HandleExtractFrame(
    const flutter::EncodableMap* args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  HandleGetThumbnail(args, std::move(result));
}

// ── transcode ─────────────────────────────────────────────────────────────────
void FfmpegKitWebosPlugin::HandleTranscode(
    const flutter::EncodableMap* args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  std::string src  = ValidatePath(RequireArg<std::string>(args, "path"), "path");
  std::string dest = ValidatePath(RequireArg<std::string>(args, "outputPath"), "outputPath");
  int64_t sid = NextSessionId();

  // ── INSTR: file validation ─────────────────────────────────────────────────
  {
    struct stat st{};
    int rc = ::stat(src.c_str(), &st);
    LogInfo(TAG) << "INSTR FILE_VALIDATE transcode: sid=" << sid
                 << " src=" << src << " dest=" << dest
                 << " stat_rc=" << rc
                 << " size=" << (rc == 0 ? (long long)st.st_size : -1LL);
  }
  // ──────────────────────────────────────────────────────────────────────────

  auto shared_result =
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(
          std::move(result));
  auto* sess = new Session{sid};
  {
    std::lock_guard<std::mutex> lock(sessions_mutex_);
    sessions_[sid] = sess;
  }

  sess->thread = std::thread([this, sess, src, dest, sid, shared_result]() {
    LogInfo(TAG) << "INSTR THREAD_START transcode: sid=" << sid;

    AVFormatContext* in_ctx  = nullptr;
    AVFormatContext* out_ctx = nullptr;
    LogInfo(TAG) << "INSTR PKT_ALLOC transcode: sid=" << sid;
    AVPacket* pkt = av_packet_alloc();
    LogInfo(TAG) << "INSTR PKT_ALLOC done transcode: sid=" << sid
                 << " pkt=" << (void*)pkt;
    int64_t packets = 0;

    auto cleanup = [&]() {
      if (pkt) {
        LogInfo(TAG) << "INSTR PKT_FREE transcode: sid=" << sid;
        av_packet_free(&pkt);
      }
      if (out_ctx) {
        LogInfo(TAG) << "INSTR OUT_CTX_FREE transcode: sid=" << sid;
        av_write_trailer(out_ctx);
        avformat_free_context(out_ctx);
      }
      if (in_ctx) {
        LogInfo(TAG) << "INSTR IN_CTX_FREE transcode: sid=" << sid;
        avformat_close_input(&in_ctx);
      }
    };
    auto fail = [&](const std::string& msg) {
      LogError(TAG) << "INSTR FAIL transcode: sid=" << sid << " msg=" << msg;
      cleanup();
      LogInfo(TAG) << "INSTR RESULT_ERROR transcode: sid=" << sid;
      PostToMainThread([shared_result, msg]() {
        shared_result->Error("TRANSCODE_FAILED", msg);
      });
      PostComplete(sid, false, msg);
      std::lock_guard<std::mutex> lk(sessions_mutex_);
      sessions_.erase(sid);
      delete sess;
    };

    // ── CHECKPOINT_1 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP1 before avformat_open_input transcode: sid=" << sid
                 << " src=" << src;
    int open_ret = avformat_open_input(&in_ctx, src.c_str(), nullptr, nullptr);
    // ── CHECKPOINT_2 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP2 after avformat_open_input transcode: sid=" << sid
                 << " ret=" << open_ret << " in_ctx=" << (void*)in_ctx;
    if (open_ret != 0)
      return fail("cannot open: " + src);

    int fsi_ret = safe_find_stream_info(in_ctx);
    // ── CHECKPOINT_3 ─────────────────────────────────────────────────────────
    LogInfo(TAG) << "INSTR CP3 after safe_find_stream_info transcode: sid=" << sid
                 << " ret=" << fsi_ret;
    if (fsi_ret < 0)
      return fail("stream info failed");

    if (avformat_alloc_output_context2(&out_ctx, nullptr, nullptr,
                                       dest.c_str()) < 0)
      return fail("cannot create output: " + dest);
    LogInfo(TAG) << "INSTR OUT_CTX transcode: sid=" << sid
                 << " out_ctx=" << (void*)out_ctx;

    const unsigned int nb_in_streams = fmtctx_nb_streams(in_ctx);
    std::vector<int> stream_map(nb_in_streams, -1);
    int out_idx = 0;
    for (unsigned int i = 0; i < nb_in_streams; ++i) {
      AVStream* in_st  = fmtctx_stream(in_ctx, i);
      if (!in_st) continue;
      AVCodecParameters* par = avstream_codecpar(in_st);
      if (!par) continue;
      if (codecpar_codec_type(par) != AVMEDIA_TYPE_AUDIO &&
          codecpar_codec_type(par) != AVMEDIA_TYPE_VIDEO &&
          codecpar_codec_type(par) != AVMEDIA_TYPE_SUBTITLE)
        continue;
      AVStream* out_st = avformat_new_stream(out_ctx, nullptr);
      if (!out_st) { fail("add stream failed"); return; }
      avcodec_parameters_copy(avstream_codecpar(out_st), par);
      avstream_set_time_base(out_st, avstream_time_base_packed(in_st));
      stream_map[i] = out_idx++;
    }

    {
      AVIOContext* pb = nullptr;
      if (avio_open(&pb, dest.c_str(), AVIO_FLAG_WRITE) < 0)
        return fail("cannot open output file");
      fmtctx_set_pb(out_ctx, pb);
    }
    if (avformat_write_header(out_ctx, nullptr) < 0)
      return fail("write header failed");

    int read_count = 0;
    while (!sess->cancel_requested.load()) {
      // ── CHECKPOINT_6 ─────────────────────────────────────────────────────
      LogInfo(TAG) << "INSTR CP6 before av_read_frame transcode: sid=" << sid
                   << " iter=" << read_count;
      int rf_ret = av_read_frame(in_ctx, pkt);
      LogInfo(TAG) << "INSTR CP6 after av_read_frame transcode: sid=" << sid
                   << " iter=" << read_count << " ret=" << rf_ret;
      if (rf_ret < 0) break;

      LogInfo(TAG) << "INSTR PKT_FIELDS transcode: sid=" << sid
                   << " iter=" << read_count
                   << " stream_index=" << pkt->stream_index
                   << " pts=" << pkt->pts
                   << " dts=" << pkt->dts
                   << " duration=" << pkt->duration
                   << " size=" << pkt->size
                   << " flags=" << pkt->flags
                   << " data=" << (void*)pkt->data;

      ++read_count;

      int si = pkt->stream_index;
      if (si >= (int)stream_map.size() || stream_map[si] < 0) {
        av_packet_unref(pkt);
        continue;
      }
      AVStream* in_st  = fmtctx_stream(in_ctx,  (unsigned int)si);
      AVStream* out_st = fmtctx_stream(out_ctx, (unsigned int)stream_map[si]);
      if (!in_st || !out_st) { av_packet_unref(pkt); continue; }
      pkt->stream_index = stream_map[si];
      {
        int64_t in_tb  = avstream_time_base_packed(in_st);
        int64_t out_tb = avstream_time_base_packed(out_st);
        AVRational in_r  = {(int)(in_tb >> 32),  (int)(uint32_t)(in_tb  & 0xFFFFFFFF)};
        AVRational out_r = {(int)(out_tb >> 32), (int)(uint32_t)(out_tb & 0xFFFFFFFF)};
        pkt->pts      = av_rescale_q(pkt->pts,      in_r, out_r);
        pkt->dts      = av_rescale_q(pkt->dts,      in_r, out_r);
        pkt->duration = av_rescale_q(pkt->duration, in_r, out_r);
      }
      av_interleaved_write_frame(out_ctx, pkt);
      av_packet_unref(pkt);
      packets++;

      if (packets % 200 == 0) {
        flutter::EncodableMap prog;
        prog[flutter::EncodableValue("type")]      = flutter::EncodableValue("progress");
        prog[flutter::EncodableValue("sessionId")] = flutter::EncodableValue(sid);
        prog[flutter::EncodableValue("packets")]   = flutter::EncodableValue(packets);
        PostEvent(prog);
      }
    }

    LogInfo(TAG) << "INSTR LOOP_END transcode: sid=" << sid
                 << " packets=" << packets << " read_count=" << read_count;

    cleanup();

    flutter::EncodableMap out;
    out[flutter::EncodableValue("sessionId")]  = flutter::EncodableValue(sid);
    out[flutter::EncodableValue("outputPath")] = flutter::EncodableValue(dest);
    out[flutter::EncodableValue("packets")]    = flutter::EncodableValue(packets);
    LogInfo(TAG) << "INSTR RESULT_SUCCESS transcode: sid=" << sid;
    PostToMainThread([shared_result, out = std::move(out)]() mutable {
      shared_result->Success(flutter::EncodableValue(out));
    });
    PostComplete(sid, true);
    std::lock_guard<std::mutex> lk(sessions_mutex_);
    sessions_.erase(sid);
    delete sess;
    LogInfo(TAG) << "INSTR THREAD_END transcode: sid=" << sid << " success";
  });

  sess->thread.detach();
}

}  // namespace

// ── C-linkage entry point ────────────────────────────────────────────────────
void FfmpegKitWebosPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  FfmpegKitWebosPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrar>(registrar));
}
