#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct stream_params {
    int32_t n_threads;
    int32_t step_ms;
    int32_t length_ms;
    int32_t keep_ms;
    int32_t capture_id;
    int32_t max_tokens;
    int32_t audio_ctx;

    float vad_thold;
    float freq_thold;

    bool speed_up;
    bool translate;
    bool print_special;
    bool no_context;
    bool no_timestamps;

    const char *language;
    const char *model;
} stream_params_t;

stream_params_t stream_default_params();

typedef struct stream_context *stream_context_t;

typedef enum {
    STREAM_OK = 0,
    STREAM_ERR_AUDIO_DEVICE = 1,
    STREAM_ERR_UNKNOWN_LANGUAGE = 2,
    STREAM_ERR_MODEL_LOAD = 3,
} stream_error_t;

// out_error is set to STREAM_OK on success, or to a specific failure reason
// when NULL is returned, so callers can tell an audio-device failure apart
// from a missing/corrupt model instead of just getting a null pointer back.
stream_context_t stream_init(stream_params_t params, stream_error_t *out_error);
void stream_free(stream_context_t ctx);

// Peak absolute sample value observed in the most recently captured chunk of
// audio, so callers can confirm the capture device is actually delivering
// non-zero PCM data (as opposed to being open but silent/disconnected).
float stream_last_level(stream_context_t ctx);

typedef int (*stream_callback_t) (const char *text, int64_t t0, int64_t t1, void *ctx);
int stream_run(stream_context_t ctx, void *callback_ctx, stream_callback_t callback);

#ifdef __cplusplus
}
#endif
