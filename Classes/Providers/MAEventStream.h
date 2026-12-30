#pragma once
#include <stddef.h>

// Owned by one request. Emit only complete SSE payloads, never partial UTF-8.
typedef struct {
    char *bytes;
    size_t capacity, used, line;
    int afterCR, firstLine, events;
} MAEventStream;

typedef int (*MAEventHandler)(const char *, size_t, void *);
// 0 = continue, 1 = handler requested stop, -1 = size/allocation error.
// Pass NULL for bytes at EOF to flush a last event without a blank line.
int MAEventFeed(MAEventStream *s, const char *bytes, size_t count, MAEventHandler emit, void *ctx);
void MAEventFree(MAEventStream *s);
