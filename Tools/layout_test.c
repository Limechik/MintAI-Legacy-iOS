#include <assert.h>
#include <math.h>
#include <stdio.h>
#define MIN(a,b) ((a)<(b)?(a):(b))
#define MAX(a,b) ((a)>(b)?(a):(b))
#ifdef MA_TEST_FLOAT
typedef float CGFloat;
#else
typedef double CGFloat;
#endif
#include "../Classes/App/MAAdaptiveLayout.h"

int main(void) {
	const int sizes[][2] = {
		{320,480},{375,667},{414,736},{744,1133},{768,1024},{810,1080},
		{820,1180},{834,1112},{834,1194},{834,1210},{1024,1366},{1032,1376}
	};
	int count = 0;
	for (unsigned i = 0; i < sizeof(sizes)/sizeof(sizes[0]); ++i)
	for (int rotated = 0; rotated < 2; ++rotated)
	for (int history = 0; history < 2; ++history)
	for (int style = 0; style < 2; ++style) {
		const CGFloat width = sizes[i][rotated];
		const CGFloat height = sizes[i][!rotated] - 64 - 49;
		CGFloat sidebar = history ? MAHistoryWidth(width) : 0;
		if (history && width >= 720) assert(sidebar >= 280 && sidebar <= 360);
		else assert(sidebar == 0);
		CGFloat pane = width - sidebar - (sidebar ? 0.5 : 0);
		CGFloat content = MAContentWidth(pane);
		assert(content <= pane && content <= 848 && content >= 320);
		assert(MAImageSide(content) + 9 + 16 <= content);
		CGFloat bar = MAComposerHeight(content, style);
		assert(bar >= 44 && bar <= 64 && bar < height);
		// Плавающая клавиатура и клавиатура на нижнем краю.
		assert(MAKeyboardTop(height, 40, height - bar - 1, bar) == height);
		assert(MAKeyboardTop(height, height - 90, height, bar) == height - 90);
		assert(MAKeyboardTop(height, height, height + 200, bar) == height);
		++count;
	}
	for (int width = 320; width <= 1600; width++) {
		assert(MATabBoundary(width, 0) == 0 && MATabBoundary(width, 3) == width);
		for (int i = 0; i < 3; ++i) {
			CGFloat slot = MATabBoundary(width, i+1) - MATabBoundary(width, i);
			assert(slot >= 100 && fabs(slot - width / 3.) < 1);
		}
		assert(width - 2*16 - 44 - 24 - MAHeaderActionWidth(width, 500) >= 104);
		CGFloat pane = width - MAHistoryWidth(width);
		assert(pane >= 320 && MAContentWidth(pane) <= pane);
		assert(MAImageSide(pane) >= 200 && MAImageSide(pane) <= 360);
	}
	printf("%d layouts, 1281 widths including tabs and header OK (CGFloat %zu-bit)\n", count, sizeof(CGFloat) * 8);
	return 0;
}
