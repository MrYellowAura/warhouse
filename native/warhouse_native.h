// The little native code the desktop versions need: sound, and encrypted
// connections between players. Phones and browsers bring both themselves.
#pragma once
#include <stdint.h>

#if defined(_WIN32)
#define WH_API extern "C" __declspec(dllexport)
#else
#define WH_API extern "C" __attribute__((visibility("default")))
#endif

// Sound. Files are MP3s in memory and are copied. All calls return at once.
// Calls may come from any thread.

// Opens the sound card. Returns 0, or -1 when there is none.
WH_API int32_t wh_audio_open(void);
// Prepares an effect that may overlap itself. Returns its number or -1.
WH_API int32_t wh_audio_load(const uint8_t* data, int32_t size, int32_t voices,
                             float volume);
WH_API void wh_audio_play(int32_t effect);
// Loops one piece of music, without decoding all of it first.
WH_API int32_t wh_audio_load_music(const uint8_t* data, int32_t size,
                                   float volume);
WH_API void wh_audio_set_music(int32_t on);
// Lets the sound card sleep. The next sound wakes it up.
WH_API void wh_audio_rest(void);
WH_API void wh_audio_close(void);

// Connections. Everything that happens is reported to one listener, which
// owns both texts and returns them with wh_free. They may be null.
enum WhEvent {
  WH_DESCRIPTION = 1,  // a: SDP, b: "offer" or "answer"
  WH_CANDIDATE = 2,    // a: candidate, b: media id
  WH_OPEN = 3,         // messages can flow
  WH_CLOSED = 4,       // over for good
  WH_MESSAGE = 5,      // a: text
};
typedef void (*WhListener)(int32_t connection, int32_t event, char* a,
                           char* b);
WH_API void wh_rtc_listen(WhListener listener);
WH_API void wh_free(char* text);

// [servers] are ICE server addresses, one per line. Returns a number or -1.
WH_API int32_t wh_rtc_create(const char* servers);
WH_API int32_t wh_rtc_offer(int32_t connection, const char* label);
WH_API int32_t wh_rtc_accept(int32_t connection, const char* sdp,
                             const char* type);
WH_API int32_t wh_rtc_add_candidate(int32_t connection, const char* candidate,
                                    const char* mid);
WH_API int32_t wh_rtc_send(int32_t connection, const char* text);
WH_API void wh_rtc_close(int32_t connection);
