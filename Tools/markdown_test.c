// Exercise the exact parser options and callback data consumed by the iOS renderer.
#include "../Classes/Chat/MAMarkdownDialect.h"
#include "entity.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

typedef struct {
    int blocks[MD_BLOCK_TD+1], spans[MD_SPAN_IMG+8];
    int checked, unchecked, right, center, refs, breaks, entities, level, max_level;
    char code[256];
} Sample;

static int equal(MD_ATTRIBUTE a, const char *s) {
    return a.size == strlen(s) && !memcmp(a.text, s, a.size);
}

static int enter(MD_BLOCKTYPE t, void *detail, void *ctx) {
    Sample *r = ctx;
    r->blocks[t]++;
    if (t == MD_BLOCK_LI) {
        MD_BLOCK_LI_DETAIL *li = detail;
        if (++r->level > r->max_level) r->max_level = r->level;
        if (li->is_task) {
            if (li->task_mark == ' ') r->unchecked++;
            else r->checked++;
        }
    }
    if (t == MD_BLOCK_OL) assert(((MD_BLOCK_OL_DETAIL *)detail)->start == 3);
    if (t == MD_BLOCK_CODE) assert(equal(((MD_BLOCK_CODE_DETAIL *)detail)->lang, "objc"));
    if (t == MD_BLOCK_TD) {
        MD_ALIGN a = ((MD_BLOCK_TD_DETAIL *)detail)->align;
        r->center += a == MD_ALIGN_CENTER;
        r->right += a == MD_ALIGN_RIGHT;
    }
    return 0;
}

static int leave(MD_BLOCKTYPE t, void *detail, void *ctx) {
    (void)detail;
    if (t == MD_BLOCK_LI) ((Sample *)ctx)->level--;
    return 0;
}

static int span(MD_SPANTYPE t, void *detail, void *ctx) {
    Sample *r = ctx;
    r->spans[t]++;
    if (t == MD_SPAN_A && equal(((MD_SPAN_A_DETAIL *)detail)->href,"https://example.org/ref"))
        r->refs++;
    if (t == MD_SPAN_IMG)
        assert(equal(((MD_SPAN_IMG_DETAIL *)detail)->src, "https://example.org/image.png"));
    return 0;
}

static int close_span(MD_SPANTYPE t, void *detail, void *ctx) {
    (void)t; (void)detail; (void)ctx;
    return 0;
}

static int read_text(MD_TEXTTYPE t, const char *s, MD_SIZE n, void *ctx) {
    Sample *r = ctx;
    if (t == MD_TEXT_ENTITY && entity_lookup(s,n)) r->entities++;
    if (t == MD_TEXT_BR) r->breaks++;
    if (t == MD_TEXT_CODE) {
        size_t used = strlen(r->code);
        assert(used+n < sizeof(r->code));
        memcpy(r->code+used,s,n);
    }
    return 0;
}

int main(void) {
    MD_PARSER p = {.flags = MA_MD_FLAGS, .enter_block = enter, .leave_block = leave,
                   .enter_span = span, .leave_span = close_span, .text = read_text};
    Sample r = {0};
    const char *s =
        "# Заголовок\n\n> 3. **текст *курсив***  \n>    строка\n"
        ">    - [x] готово\n>    - [ ] ~~позже~~\n\n"
        "| слева | центр | справа |\n| :--- | :---: | ---: |\n| a\\|b | | &amp; |\n\n"
        "[ссылка][id] https://example.com www.example.org test@example.org\n\n"
        "![фото](https://example.org/image.png)\n\n[id]: https://example.org/ref\n\n"
        "---\n\n```objc\n**literal** <br> &amp;\n```\n";
    assert(md_parse(s,strlen(s),&p,&r) == 0);
    assert(r.blocks[MD_BLOCK_H] == 1 && r.blocks[MD_BLOCK_HR] == 1);
    assert(r.blocks[MD_BLOCK_QUOTE] == 1 && r.max_level == 2 && r.level == 0);
    assert(r.checked == 1 && r.unchecked == 1 && r.breaks == 1);
    assert(r.spans[MD_SPAN_EM] == 1 && r.spans[MD_SPAN_STRONG] == 1 && r.spans[MD_SPAN_DEL] == 1);
    assert(r.spans[MD_SPAN_A] == 4 && r.refs == 1 && r.spans[MD_SPAN_IMG] == 1);
    assert(r.blocks[MD_BLOCK_TD] == 3 && r.right == 1 && r.center == 1 && r.entities == 1);
    assert(!strcmp(r.code, "**literal** <br> &amp;\n"));
    puts("Markdown chat sample OK");
    return 0;
}
