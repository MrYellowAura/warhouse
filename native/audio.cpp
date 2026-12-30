#include <memory>
#include <mutex>
#include <vector>

#define MINIAUDIO_IMPLEMENTATION
#define MA_NO_ENCODING
#define MA_NO_GENERATION
#define MA_NO_FLAC
#define MA_NO_WAV
#define MA_NO_JACK
#include "miniaudio.h"
#include "warhouse_native.h"

namespace {

constexpr ma_uint32 kRate = 44100;
constexpr ma_uint32 kChannels = 2;

struct Voice {
  ma_audio_buffer_ref data;
  ma_sound sound;
};

struct Effect {
  // Decoded once, shared by all voices.
  void* pcm = nullptr;
  std::vector<std::unique_ptr<Voice>> voices;
  size_t next = 0;
};

struct Music {
  std::vector<uint8_t> file;
  ma_decoder decoder;
  ma_sound sound;
};

std::mutex lock;
std::unique_ptr<ma_engine> engine;
std::vector<std::unique_ptr<Effect>> effects;
std::unique_ptr<Music> music;
bool resting = false;

void wake() {
  if (resting && ma_engine_start(engine.get()) == MA_SUCCESS) resting = false;
}

void release(Effect& effect) {
  for (auto& voice : effect.voices) {
    ma_sound_uninit(&voice->sound);
    ma_audio_buffer_ref_uninit(&voice->data);
  }
  ma_free(effect.pcm, nullptr);
}

}  // namespace

WH_API int32_t wh_audio_open(void) {
  std::lock_guard<std::mutex> guard(lock);
  if (engine) return 0;
  auto fresh = std::make_unique<ma_engine>();
  auto config = ma_engine_config_init();
  config.sampleRate = kRate;
  config.channels = kChannels;
  // Short enough to feel immediate, long enough for a slow processor.
  config.periodSizeInMilliseconds = 20;
  if (ma_engine_init(&config, fresh.get()) != MA_SUCCESS) return -1;
  engine = std::move(fresh);
  resting = false;
  return 0;
}

WH_API int32_t wh_audio_load(const uint8_t* data, int32_t size, int32_t voices,
                             float volume) {
  auto effect = std::make_unique<Effect>();
  auto format = ma_decoder_config_init(ma_format_s16, kChannels, kRate);
  ma_uint64 frames = 0;
  if (ma_decode_memory(data, static_cast<size_t>(size), &format, &frames,
                       &effect->pcm) != MA_SUCCESS) {
    return -1;
  }
  std::lock_guard<std::mutex> guard(lock);
  if (engine) {
    for (int32_t i = 0; i < voices; i++) {
      auto voice = std::make_unique<Voice>();
      if (ma_audio_buffer_ref_init(ma_format_s16, kChannels, effect->pcm,
                                   frames, &voice->data) != MA_SUCCESS) {
        break;
      }
      voice->data.sampleRate = kRate;
      if (ma_sound_init_from_data_source(
              engine.get(), &voice->data,
              MA_SOUND_FLAG_NO_PITCH | MA_SOUND_FLAG_NO_SPATIALIZATION,
              nullptr, &voice->sound) != MA_SUCCESS) {
        break;
      }
      ma_sound_set_volume(&voice->sound, volume);
      effect->voices.push_back(std::move(voice));
    }
  }
  if (effect->voices.empty()) {
    release(*effect);
    return -1;
  }
  effects.push_back(std::move(effect));
  return static_cast<int32_t>(effects.size()) - 1;
}

WH_API void wh_audio_play(int32_t id) {
  std::lock_guard<std::mutex> guard(lock);
  if (!engine || id < 0 || id >= static_cast<int32_t>(effects.size())) return;
  wake();
  auto& effect = *effects[id];
  auto& sound = effect.voices[effect.next]->sound;
  effect.next = (effect.next + 1) % effect.voices.size();
  ma_sound_seek_to_pcm_frame(&sound, 0);
  ma_sound_start(&sound);
}

WH_API int32_t wh_audio_load_music(const uint8_t* data, int32_t size,
                                   float volume) {
  std::lock_guard<std::mutex> guard(lock);
  if (!engine) return -1;
  if (music) return 0;
  auto fresh = std::make_unique<Music>();
  fresh->file.assign(data, data + size);
  auto format = ma_decoder_config_init(ma_format_f32, kChannels, kRate);
  if (ma_decoder_init_memory(fresh->file.data(), fresh->file.size(), &format,
                             &fresh->decoder) != MA_SUCCESS) {
    return -1;
  }
  if (ma_sound_init_from_data_source(
          engine.get(), &fresh->decoder,
          MA_SOUND_FLAG_NO_PITCH | MA_SOUND_FLAG_NO_SPATIALIZATION, nullptr,
          &fresh->sound) != MA_SUCCESS) {
    ma_decoder_uninit(&fresh->decoder);
    return -1;
  }
  ma_sound_set_looping(&fresh->sound, MA_TRUE);
  ma_sound_set_volume(&fresh->sound, volume);
  music = std::move(fresh);
  return 0;
}

WH_API void wh_audio_set_music(int32_t on) {
  std::lock_guard<std::mutex> guard(lock);
  if (!engine || !music) return;
  if (on) {
    wake();
    ma_sound_start(&music->sound);
  } else {
    ma_sound_stop(&music->sound);
  }
}

WH_API void wh_audio_rest(void) {
  std::lock_guard<std::mutex> guard(lock);
  if (!engine || resting) return;
  if (music && ma_sound_is_playing(&music->sound)) return;
  if (ma_engine_stop(engine.get()) == MA_SUCCESS) resting = true;
}

WH_API void wh_audio_close(void) {
  std::lock_guard<std::mutex> guard(lock);
  if (!engine) return;
  ma_engine_stop(engine.get());
  for (auto& effect : effects) release(*effect);
  effects.clear();
  if (music) {
    ma_sound_uninit(&music->sound);
    ma_decoder_uninit(&music->decoder);
    music.reset();
  }
  ma_engine_uninit(engine.get());
  engine.reset();
}
