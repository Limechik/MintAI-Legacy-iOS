#include "../Classes/Providers/MAEventStream.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char *expected[] = {
    "{\"choices\":[{\"delta\":{\"content\":\"Привет 🌿\"}}]}",
    "{\"type\":\"content_block_delta\",\n\"delta\":{\"type\":\"text_delta\",\"text\":\"**OK**\"}}",
    "[DONE]"
};

static int check(const char *p, size_t n, void *ctx) {
    size_t *count = ctx;
    assert(*count < 3);
    const char *want = expected[(*count)++];
    assert(n == strlen(want) && !memcmp(want, p, n));
    return *count == 3;
}

int main(void) {
    const char *wire =
        "\xef\xbb\xbf: ping\r\n\r\nid: 12\r\n"
        "data: {\"choices\":[{\"delta\":{\"content\":\"Привет 🌿\"}}]}\r\n\r\n"
        "event: content_block_delta\n"
        "data:{\"type\":\"content_block_delta\",\n"
        "data: \"delta\":{\"type\":\"text_delta\",\"text\":\"**OK**\"}}\n\n"
        "data: [DONE]\r\rdata: ignored\n\n";
    for (size_t width=1; width<=strlen(wire); ++width) {
        MAEventStream s = {0};
        size_t count = 0;
        int stopped = 0;
        for (size_t pos=0; pos<strlen(wire) && !stopped; pos+=width) {
            size_t n = strlen(wire)-pos;
            stopped = MAEventFeed(&s, wire+pos, n<width?n:width, check, &count);
        }
        assert(stopped == 1 && count == 3 && s.events == 3);
        MAEventFree(&s);
    }
    MAEventStream s = {0};
    size_t count = 2;
    assert(!MAEventFeed(&s, "data: [DONE]", 12, check, &count));
    assert(MAEventFeed(&s, NULL, 0, check, &count)==1 && count==3);
    MAEventFree(&s);

    const char *plain = "{\"choices\":[]}\n";
    assert(!MAEventFeed(&s, plain, strlen(plain), check, &count));
    assert(!MAEventFeed(&s, NULL, 0, check, &count) && !s.events);
    MAEventFree(&s);

    char buf[4096];
    memset(buf, 'a', sizeof(buf));
    for (int i=0; i<512; i++) assert(!MAEventFeed(&s,buf,sizeof(buf),check,&count));
    assert(MAEventFeed(&s,"x",1,check,&count)==-1);
    MAEventFree(&s);
    printf("SSE OK: %zu chunk sizes, UTF-8, CRLF, comments, multiline, stop, EOF, JSON, size limit\n",strlen(wire));
    return 0;
}
