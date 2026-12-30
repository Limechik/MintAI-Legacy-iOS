#include "MAEventStream.h"
#include <stdlib.h>
#include <string.h>

static int endLine(MAEventStream *s, MAEventHandler emit, void *ctx) {
    size_t n = s->used - s->line;
    char *p = n ? s->bytes + s->line : NULL;
    if (!s->firstLine && n >= 3 && !memcmp(p, "\xef\xbb\xbf", 3)) {
        p += 3;
        n -= 3;
    }
    s->firstLine = 1;
    if (!n) {
        size_t size = s->line;
        s->line = s->used = 0;
        if (!size) return 0;
        s->events++;
        return emit(s->bytes, size-1, ctx) ? 1 : 0;
    }
    // Compact data fields in place. Ignore comment, event, id and retry lines.
    if (n >= 5 && !memcmp(p,"data:",5)) {
        p += 5;
        n -= 5;
        if (n && *p == ' ') { ++p; --n; }
        memmove(s->bytes + s->line, p, n);
        s->line += n;
        s->bytes[s->line++] = '\n';
    }
    s->used = s->line;
    return 0;
}

int MAEventFeed(MAEventStream *s, const char *bytes, size_t count, MAEventHandler emit, void *ctx) {
    if (!bytes) {
        if (s->used != s->line && endLine(s, emit, ctx)) return 1;
        return endLine(s, emit, ctx);
    }
    for (size_t i = 0; i < count; ++i) {
        char c = bytes[i];
        int skip = s->afterCR && c == '\n';
        s->afterCR = c == '\r';
        if (skip) continue;
        if (c == '\r' || c == '\n') {
            if (endLine(s, emit, ctx)) return 1;
            continue;
        }
        if (s->used == s->capacity) {
            if (s->capacity >= 2*1024*1024) return -1;
            size_t next = s->capacity ? s->capacity * 2 : 512;
            char *newBytes = realloc(s->bytes, next);
            if (!newBytes) return -1;
            s->bytes = newBytes;
            s->capacity = next;
        }
        s->bytes[s->used++] = c;
    }
    return 0;
}

void MAEventFree(MAEventStream *s) {
    free(s->bytes);
    *s = (MAEventStream){0};
}
