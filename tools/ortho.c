/* Depth and face number of the nearest surface seen along an axis. gcc -O3 -shared -fPIC */
#include <math.h>
void ortho(const float *t, int n, float u0, float v0, float scale, int w, int h, float *depth, int *id) {
	/* t: n triangles of (u, v, d), larger d nearer. */
	for (int i = 0; i < n; i++) {
		const float *a = t + i * 9;
		float x[3], y[3], z[3];
		for (int k = 0; k < 3; k++) { x[k] = (a[k*3] - u0) * scale; y[k] = (a[k*3+1] - v0) * scale; z[k] = a[k*3+2]; }
		float area = (x[1]-x[0])*(y[2]-y[0]) - (x[2]-x[0])*(y[1]-y[0]);
		if (fabsf(area) < 1e-6f) continue;
		int x0 = (int)fmaxf(0, floorf(fminf(x[0], fminf(x[1], x[2])))), x1 = (int)fminf(w-1, ceilf(fmaxf(x[0], fmaxf(x[1], x[2]))));
		int y0 = (int)fmaxf(0, floorf(fminf(y[0], fminf(y[1], y[2])))), y1 = (int)fminf(h-1, ceilf(fmaxf(y[0], fmaxf(y[1], y[2]))));
		for (int q = y0; q <= y1; q++) for (int p = x0; p <= x1; p++) {
			float px = p + .5f, py = q + .5f;
			float b = ((px-x[0])*(y[2]-y[0]) - (x[2]-x[0])*(py-y[0])) / area, c = ((x[1]-x[0])*(py-y[0]) - (px-x[0])*(y[1]-y[0])) / area;
			if (b < -1e-4f || c < -1e-4f || b + c > 1.0002f) continue;
			float d = z[0] + b*(z[1]-z[0]) + c*(z[2]-z[0]);
			int o = q*w + p;
			if (d > depth[o]) { depth[o] = d; id[o] = i; }
		}
	}
}
