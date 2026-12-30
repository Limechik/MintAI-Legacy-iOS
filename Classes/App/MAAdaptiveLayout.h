#pragma once
// Единицы — точки в окне приложения. Ширина колонки учитывает и боковую панель.
static inline CGFloat MAHistoryWidth(CGFloat width) {
	return width < 720 ? 0 : MIN(360, MAX(280, floor(width * 0.32)));
}

static inline CGFloat MAContentWidth(CGFloat width) {
	return width < 600 ? width : MIN(848, width - 48);
}

static inline CGFloat MAImageSide(CGFloat width) {
	return MIN(360, MAX(200, floor(width * 0.45)));
}

static inline CGFloat MAKeyboardTop(CGFloat height, CGFloat top, CGFloat bottom, CGFloat barHeight) {
	// Плавающая клавиатура над панелью ввода не забирает всю нижнюю часть окна.
	if (bottom <= height - barHeight || top >= height) return height;
	return MAX(0, top);
}

static inline CGFloat MAComposerHeight(CGFloat width, int expressive) {
	return expressive ? 64 : (width >= 600 ? 56 : 44);
}

static inline CGFloat MATabBoundary(CGFloat width, int index) {
	return floor(width * index / 3);
}

static inline CGFloat MAHeaderActionWidth(CGFloat width, CGFloat preferred) {
	return MIN(MAX(76, preferred), MIN(210, floor(width * .36)));
}
