// Which triangles of a vehicle can be seen from outside? Orthographic depth buffers from many directions.
// Built on demand by tools/import_fleet.py.
#include <math.h>
#include <stdlib.h>
#include <string.h>
void visible(const float *p, int n, const float *dirs, int views, int size, float reach, float slack, unsigned char *seen) {
	float *depth = malloc(sizeof(float) * size * size);
	float *q = malloc(sizeof(float) * n * 9);
	for (int v = 0; v < views; v++) {
		const float *m = dirs + v * 9;
		for (int i = 0; i < size * size; i++) depth[i] = -1e9f;
		for (int i = 0; i < n * 3; i++) {
			const float *a = p + i * 3;
			q[i * 3] = (m[0] * a[0] + m[1] * a[1] + m[2] * a[2]) / reach * size * 0.5f + size * 0.5f;
			q[i * 3 + 1] = (m[3] * a[0] + m[4] * a[1] + m[5] * a[2]) / reach * size * 0.5f + size * 0.5f;
			q[i * 3 + 2] = m[6] * a[0] + m[7] * a[1] + m[8] * a[2];
		}
		for (int t = 0; t < n; t++) {
			const float *a = q + t * 9, *b = a + 3, *c = a + 6;
			float area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1]);
			if (fabsf(area) < 1e-6f) continue;
			int x0 = fmaxf(0, floorf(fminf(a[0], fminf(b[0], c[0])))), x1 = fminf(size - 1, ceilf(fmaxf(a[0], fmaxf(b[0], c[0]))));
			int y0 = fmaxf(0, floorf(fminf(a[1], fminf(b[1], c[1])))), y1 = fminf(size - 1, ceilf(fmaxf(a[1], fmaxf(b[1], c[1]))));
			for (int y = y0; y <= y1; y++) for (int x = x0; x <= x1; x++) {
				float px = x + 0.5f, py = y + 0.5f;
				float u = ((b[0] - px) * (c[1] - py) - (c[0] - px) * (b[1] - py)) / area;
				float w = ((c[0] - px) * (a[1] - py) - (a[0] - px) * (c[1] - py)) / area;
				float r = 1 - u - w;
				if (u < 0 || w < 0 || r < 0) continue;
				float z = u * a[2] + w * b[2] + r * c[2];
				if (z > depth[y * size + x]) depth[y * size + x] = z;
			}
		}
		for (int t = 0; t < n; t++) {
			if (seen[t]) continue;
			const float *a = q + t * 9;
			static const float at[7][3] = {{.334f,.333f,.333f},{.8f,.1f,.1f},{.1f,.8f,.1f},{.1f,.1f,.8f},{.45f,.45f,.1f},{.1f,.45f,.45f},{.45f,.1f,.45f}};
			for (int k = 0; k < 7; k++) {
				float x = 0, y = 0, z = 0;
				for (int j = 0; j < 3; j++) { x += at[k][j] * a[j * 3]; y += at[k][j] * a[j * 3 + 1]; z += at[k][j] * a[j * 3 + 2]; }
				int i = (int)x, l = (int)y;
				if (i < 0 || l < 0 || i >= size || l >= size) continue;
				if (z > depth[l * size + i] - slack) { seen[t] = 1; break; }
			}
		}
	}
	free(depth);
	free(q);
}
