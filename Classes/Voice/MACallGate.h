#ifndef MA_CALL_GATE_H
#define MA_CALL_GATE_H
// Время измеряется по записанным аудиоданным, а не количеству кадров UI.
typedef struct {
	double start, last, voiced, previous;
	int active;
} MACallGate;
typedef enum { MAListen, MARestart, MARecognize } MAGateAction;
static inline MAGateAction MACallGateStep(MACallGate *gate, double time, float level,
                                          float threshold, double silence, double limit) {
	double dt = time - gate->previous;
	gate->previous = time;
	if (dt <= 0) return MAListen;
	if (dt > 0.1) dt = 0.1;
	if (level >= threshold * (gate->active ? 0.8f : 1.f)) {
		if (!gate->active && time - gate->last > 0.18) gate->voiced = 0;
		if (!gate->voiced) gate->start = time;
		gate->voiced += dt;
		gate->last = time;
		if (gate->voiced >= 0.18) gate->active = 1;
	}
	if (!gate->active) return (time >= 8 && time - gate->last > 0.25) || time >= 9 ? MARestart : MAListen;
	if (time - gate->start >= limit - 0.45 || time - gate->last >= silence) return MARecognize;
	return MAListen;
}
#endif
