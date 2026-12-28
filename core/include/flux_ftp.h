#pragma once
#include <stdint.h>

// Ядро Flux FTP. Все строки — UTF-8, данные — JSON.
#ifdef __cplusplus
extern "C" {
#endif

// События приходят из рабочих потоков: "reply" (ответ на вызов), "transfers", "log", "connect-phase".
typedef void (*flux_event)(void *context, const char *name, const char *json);

void flux_init(const char *config_dir, flux_event callback, void *context);
// Выполняет команду в фоне; ответ приходит событием "reply": {"id", "ok"} или {"id", "error"}.
void flux_call(uint64_t id, const char *command, const char *args);
// Закрывает соединения и больше не вызывает callback.
void flux_shutdown(void);

#ifdef __cplusplus
}
#endif
