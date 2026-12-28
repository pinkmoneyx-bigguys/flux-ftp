#pragma once
#include <stdint.h>

// The core of Flux FTP. Strings are UTF-8, data is JSON.
#ifdef __cplusplus
extern "C" {
#endif

// Events come from worker threads: "reply" (the answer to a call), "transfers", "log", "phase", "question",
// "task", "found", "edited".
typedef void (*flux_event)(void *context, const char *name, const char *json);

void flux_init(const char *config_dir, flux_event callback, void *context);
// Runs a command in the background; the answer comes as a "reply" event: {"id", "ok"} or {"id", "error"}.
void flux_call(uint64_t id, const char *command, const char *args);
// Closes the connections; the callback is not called any more.
void flux_shutdown(void);

#ifdef __cplusplus
}
#endif
