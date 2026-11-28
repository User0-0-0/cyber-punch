float barrier_stripe(float phase) {
	float phase_aa = clamp(fwidth(phase), 0.001, 0.15);
	float line_distance = abs(fract(phase + 0.5) - 0.5);
	return 1.0 - smoothstep(0.035, 0.035 + phase_aa, line_distance);
}
