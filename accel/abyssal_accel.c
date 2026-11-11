/*
 * Abyssal's compiled helpers (GDExtension, C).
 *
 * The per-frame arithmetic that GDScript is slowest at, compiled. Every
 * helper has a GDScript twin in game/native/accel.gd that gives the same
 * result; the game uses this library where the platform has it and the
 * twin everywhere else (the web build, a platform the library was not built
 * for). Nothing here touches the simulation or its random numbers.
 *
 * One static class, AbyssalAccel. Each method takes two PackedFloat64Array
 * (the data and its parameters) and returns an Array of packed arrays:
 *
 *   trail_mesh(samples, params) -> [PackedVector3Array vertices,
 *       PackedColorArray colours, PackedVector2Array uvs,
 *       PackedInt32Array indices]
 *     The engine trails' ribbons (engine_trails.gd). See trail_mesh below
 *     for the layouts.
 *
 *   fish_update(state, params) -> [PackedFloat64Array state,
 *       PackedFloat32Array rows, PackedFloat64Array [changed]]
 *     The small fish, one frame (small_fish.gd).
 *
 *   sprite_buffer(requests, params) -> [PackedFloat32Array buffer,
 *       PackedFloat64Array [count]]
 *     A pool of camera-facing sprites as one MultiMesh buffer (the bubbles
 *     in combat_effects.gd).
 *
 *   wake_update(state, params) -> [PackedFloat64Array state,
 *       PackedFloat64Array sprite requests, PackedFloat64Array [timer, serial]]
 *     The player's engine wash, one frame.
 *
 *   surface_luma, box_filter, surface_compose(data, params) ->
 *       [PackedFloat32Array]
 *     The material hints inferred from a colour atlas (imported_surface.gd).
 *
 *   mesh_arrays(vertices, params) -> [PackedVector3Array vertices,
 *       PackedVector3Array normals, PackedVector2Array uvs,
 *       PackedVector2Array bones, PackedColorArray colours]
 *   bone_bounds(vertices, counts) -> [PackedFloat64Array]
 *     An imported model's vertex arrays and its bones' boxes
 *     (model_library.gd).
 *
 * Built for every exported platform by accel/build.py.
 */
#include <math.h>
#include <stdint.h>
#include <string.h>
#include <stdlib.h>

#include "include/gdextension_interface.h"

#if defined(_WIN32)
#define AB_EXPORT __declspec(dllexport)
#else
#define AB_EXPORT __attribute__((visibility("default")))
#endif

/* ------------------------------------------------------------ Godot types */

/* Opaque storage for builtin types (64-bit builds, single-precision reals). */
typedef struct { _Alignas(8) uint8_t data[16]; } Packed;
typedef struct { _Alignas(8) uint8_t data[8]; } ArrayBox;
typedef struct { _Alignas(8) uint8_t data[8]; } Name;
typedef struct { _Alignas(8) uint8_t data[8]; } Text;

enum { T_F64, T_F32, T_V2, T_V3, T_COLOR, T_I32, T_COUNT };
static const GDExtensionVariantType PACKED_TYPES[T_COUNT] = {
	GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY, GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY,
	GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY, GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY,
	GDEXTENSION_VARIANT_TYPE_PACKED_COLOR_ARRAY, GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY,
};

static GDExtensionInterfaceGetProcAddress get_proc;
static GDExtensionClassLibraryPtr library;
static GDExtensionInterfaceVariantGetType variant_get_type;
static GDExtensionInterfaceStringNameNewWithLatin1Chars string_name_new;
static GDExtensionInterfaceStringNewWithLatin1Chars string_new;
static GDExtensionInterfaceClassdbRegisterExtensionClass6 register_class;
static GDExtensionInterfaceClassdbRegisterExtensionClassMethod register_method;
static GDExtensionInterfaceClassdbUnregisterExtensionClass unregister_class;
static GDExtensionInterfacePackedFloat64ArrayOperatorIndexConst f64_at;
static GDExtensionInterfacePackedFloat64ArrayOperatorIndex f64_mut;
static GDExtensionInterfacePackedFloat32ArrayOperatorIndex f32_at;
static GDExtensionInterfacePackedVector2ArrayOperatorIndex v2_at;
static GDExtensionInterfacePackedVector3ArrayOperatorIndex v3_at;
static GDExtensionInterfacePackedColorArrayOperatorIndex color_at;
static GDExtensionInterfacePackedInt32ArrayOperatorIndex i32_at;
static GDExtensionInterfaceArrayOperatorIndex array_at;
static GDExtensionPtrConstructor packed_new[T_COUNT], array_new;
static GDExtensionPtrDestructor packed_free[T_COUNT], array_free, string_name_free, string_free;
static GDExtensionPtrBuiltInMethod packed_size[T_COUNT], packed_resize[T_COUNT], array_resize;
static GDExtensionTypeFromVariantConstructorFunc f64_from_variant;
static GDExtensionVariantFromTypeConstructorFunc variant_from_packed[T_COUNT], variant_from_array;

static int64_t size_of(int type, const Packed *p) {
	int64_t n = 0;
	packed_size[type]((GDExtensionTypePtr)p, NULL, &n, 0);
	return n;
}

/* A new packed array of `count` elements (uninitialised storage in `p`). */
static void make(int type, Packed *p, int64_t count) {
	packed_new[type](p, NULL);
	const GDExtensionConstTypePtr args[1] = { &count };
	int64_t err = 0;
	packed_resize[type](p, args, &err, 1);
}

static void shrink(int type, Packed *p, int64_t count) {
	const GDExtensionConstTypePtr args[1] = { &count };
	int64_t err = 0;
	packed_resize[type](p, args, &err, 1);
}

/* Fills `out` (a constructed Array) with the packed arrays, which it then
 * holds; ours are freed. */
static void deliver(ArrayBox *out, const int *types, Packed *items, int count) {
	int64_t n = count;
	const GDExtensionConstTypePtr args[1] = { &n };
	int64_t err = 0;
	array_resize(out, args, &err, 1);
	for (int i = 0; i < count; i++) {
		GDExtensionVariantPtr slot = array_at(out, i);
		variant_from_packed[types[i]](slot, &items[i]);
		packed_free[types[i]](&items[i]);
	}
}

/* ------------------------------------------------------------ trail_mesh */

/* samples: per sample x, y, z (in the open world), born, power, stroke.
 * params: anchor x, y, z; camera x, y, z (in the view); clock; base (the
 *   whole turn the pattern is measured from); life; break distance; then the
 *   number of tracks and, for each, the index of its first sample, and the
 *   total sample count. Samples of one track and stroke join into a ribbon. */
#define SAMPLE 6
#define TRAIL_PARAMS 11

static void trail_mesh(const Packed *samples, const Packed *params, ArrayBox *out) {
	int64_t floats = size_of(T_F64, samples), np = size_of(T_F64, params);
	int types[4] = { T_V3, T_COLOR, T_V2, T_I32 };
	Packed items[4];
	int64_t n = floats / SAMPLE;
	const double *s = n > 0 ? f64_at(samples, 0) : NULL;
	const double *p = np > 0 ? f64_at(params, 0) : NULL;
	int64_t tracks = np >= TRAIL_PARAMS ? (int64_t)p[10] : 0;
	if (np < TRAIL_PARAMS + tracks + 1 || n < 2) {
		for (int i = 0; i < 4; i++) make(types[i], &items[i], 0);
		deliver(out, types, items, 4);
		return;
	}
	double ax = p[0], ay = p[1], az = p[2], cx = p[3], cy = p[4], cz = p[5];
	double clock = p[6], base = p[7], life = p[8], brk = p[9];
	make(T_V3, &items[0], n * 2);
	make(T_COLOR, &items[1], n * 2);
	make(T_V2, &items[2], n * 2);
	make(T_I32, &items[3], (n - 1) * 6);
	float *vertices = (float *)v3_at(&items[0], 0);
	float *colours = (float *)color_at(&items[1], 0);
	float *uvs = (float *)v2_at(&items[2], 0);
	int32_t *faces = i32_at(&items[3], 0);
	double *points = (double *)malloc(sizeof(double) * 3 * n);
	int64_t *owner = (int64_t *)malloc(sizeof(int64_t) * n);
	int64_t face_count = 0;
	if (points && owner) {
		/* Each sample's track, so neighbours of another track never join. */
		for (int64_t t = 0; t < tracks; t++) {
			int64_t from = (int64_t)p[TRAIL_PARAMS + t], to = (int64_t)p[TRAIL_PARAMS + t + 1];
			for (int64_t i = from; i < to && i < n; i++) if (i >= 0) owner[i] = t;
		}
		for (int64_t i = 0; i < n; i++) {
			const double *q = s + i * SAMPLE;
			double age = clock - q[3];
			/* Churned water rises slowly as it slows. */
			points[i * 3] = q[0] - ax;
			points[i * 3 + 1] = q[1] - ay + age * age * .22;
			points[i * 3 + 2] = q[2] - az;
		}
		for (int64_t i = 0; i < n; i++) {
			const double *q = s + i * SAMPLE;
			int same_before = i > 0 && owner[i - 1] == owner[i] && s[(i - 1) * SAMPLE + 5] == q[5];
			int same_after = i + 1 < n && owner[i + 1] == owner[i] && s[(i + 1) * SAMPLE + 5] == q[5];
			int64_t lo = same_before ? i - 1 : i, hi = same_after ? i + 1 : i;
			double *a = points + lo * 3, *b = points + hi * 3, *c = points + i * 3;
			/* In single precision, as the GDScript twin's Vector3s are. */
			float axis[3] = { (float)(b[0] - a[0]), (float)(b[1] - a[1]), (float)(b[2] - a[2]) };
			float view[3] = { (float)(cx - c[0]), (float)(cy - c[1]), (float)(cz - c[2]) };
			float right[3] = { 0, 0, 0 };
			if (axis[0] * axis[0] + axis[1] * axis[1] + axis[2] * axis[2] > .00001f) {
				right[0] = axis[1] * view[2] - axis[2] * view[1];
				right[1] = axis[2] * view[0] - axis[0] * view[2];
				right[2] = axis[0] * view[1] - axis[1] * view[0];
			}
			float length2 = right[0] * right[0] + right[1] * right[1] + right[2] * right[2];
			if (length2 < .00001f) { right[0] = 1; right[1] = 0; right[2] = 0; length2 = 1; }
			double age = clock - q[3], power = q[4];
			float width = (float)((.2 + power * .22) * (1.0 + age * 1.25));
			float scale = width / sqrtf(length2);
			for (int side = 0; side < 2; side++) {
				float sign = side ? 1.0f : -1.0f;
				int64_t v = i * 2 + side;
				for (int k = 0; k < 3; k++) vertices[v * 3 + k] = (float)c[k] + right[k] * scale * sign;
				double fade = 1.0 - age / life;
				fade = fade > 0 ? pow(fade, 1.45) : 0;
				colours[v * 4] = (float)(fade * (.65 + power * .55));
				colours[v * 4 + 1] = (float)power;
				colours[v * 4 + 2] = 0;
				colours[v * 4 + 3] = 1;
				uvs[v * 2] = (float)side;
				uvs[v * 2 + 1] = (float)(q[3] - base);
			}
			if (same_before) {
				double dx = c[0] - points[(i - 1) * 3], dy = c[1] - points[(i - 1) * 3 + 1], dz = c[2] - points[(i - 1) * 3 + 2];
				float gap = (float)(dx * dx + dy * dy + dz * dz);
				if (gap >= .0001f && gap <= brk * brk) {
					int32_t a0 = (int32_t)((i - 1) * 2), b0 = (int32_t)(i * 2);
					int32_t quad[6] = { a0, a0 + 1, b0, b0, a0 + 1, b0 + 1 };
					memcpy(faces + face_count, quad, sizeof(quad));
					face_count += 6;
				}
			}
		}
	}
	free(points);
	free(owner);
	shrink(T_I32, &items[3], face_count);
	deliver(out, types, items, 4);
}

/* ------------------------------------------------------------ fish_update */

/* The small fish (small_fish.gd), one frame. Layouts at Accel.FISH_SLOT in
 * game/native/accel.gd. Vector3 arithmetic is done in single precision and
 * scalars in double, as the GDScript twin does, so both agree closely. */
#define FISH_SLOT 30
#define FISH_PARAMS 81
#define FISH_ROWS (4 * 128 * 4)
#define FISH_TAU 6.28318530717958647692

typedef struct { float x, y, z; } V3;
static V3 v3(float x, float y, float z) { V3 v = { x, y, z }; return v; }
static V3 v3_add(V3 a, V3 b) { return v3(a.x + b.x, a.y + b.y, a.z + b.z); }
static V3 v3_sub(V3 a, V3 b) { return v3(a.x - b.x, a.y - b.y, a.z - b.z); }
static V3 v3_mul(V3 a, V3 b) { return v3(a.x * b.x, a.y * b.y, a.z * b.z); }
static V3 v3_scale(V3 a, float s) { return v3(a.x * s, a.y * s, a.z * s); }
static float v3_dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static float v3_length(V3 a) { return sqrtf(v3_dot(a, a)); }
static V3 v3_limit(V3 a, float limit) {
	float l = v3_length(a);
	if (l > 0 && limit < l) a = v3_scale(v3(a.x / l, a.y / l, a.z / l), limit);
	return a;
}
static V3 v3_normalized(V3 a) {
	float l2 = v3_dot(a, a);
	if (l2 == 0) return v3(0, 0, 0);
	float l = sqrtf(l2);
	return v3(a.x / l, a.y / l, a.z / l);
}
static float lerp_f(float a, float b, float w) { return a + w * (b - a); }
static float clamp_f(float v, float lo, float hi) { return v < lo ? lo : (v > hi ? hi : v); }
static double lerp_d(double a, double b, double w) { return a + w * (b - a); }
static double fposmod_d(double x, double y) {
	double v = fmod(x, y);
	if ((v < 0 && y > 0) || (v > 0 && y < 0)) v += y;
	return v + 0.0;
}
static double smoothstep_d(double from, double to, double s) {
	double t = (s - from) / (to - from);
	t = t < 0 ? 0 : (t > 1 ? 1 : t);
	return t * t * (3.0 - 2.0 * t);
}
static double move_toward_d(double from, double to, double delta) {
	return fabs(to - from) <= delta ? to : from + (to > from ? delta : -delta);
}

static double fish_hash(V3 block, int64_t slot, double salt) {
	float d = v3_dot(block, v3(127.1f, 311.7f, 74.7f));
	return fposmod_d(sin((double)d + (double)slot * 19.19 + salt) * 43758.5453, 1.0);
}
static double ground_hash(double x, double z, double salt) {
	return fposmod_d(sin(x * 127.1 + z * 311.7 + salt) * 43758.5453, 1.0);
}
static double richness(double x, double z, double ground, double barren) {
	double u = x / ground, v = z / ground, cx = floor(u), cz = floor(v);
	double fx = u - cx, fz = v - cz;
	fx = fx * fx * (3.0 - 2.0 * fx);
	fz = fz * fz * (3.0 - 2.0 * fz);
	double near = lerp_d(ground_hash(cx, cz, 1.3), ground_hash(cx + 1.0, cz, 1.3), fx);
	double far = lerp_d(ground_hash(cx, cz + 1.0, 1.3), ground_hash(cx + 1.0, cz + 1.0, 1.3), fx);
	return lerp_d(barren, 1.0, smoothstep_d(.3, .7, lerp_d(near, far, fz)));
}

static void fish_update(const Packed *source, const Packed *params, ArrayBox *out) {
	int types[3] = { T_F64, T_F32, T_F64 };
	Packed items[3];
	int64_t floats = size_of(T_F64, source), np = size_of(T_F64, params);
	make(T_F64, &items[0], floats);
	make(T_F32, &items[1], FISH_ROWS);
	make(T_F64, &items[2], 1);
	double *state = floats > 0 ? f64_mut(&items[0], 0) : NULL;
	float *rows = f32_at(&items[1], 0);
	double *flags = f64_mut(&items[2], 0);
	memset(rows, 0, sizeof(float) * FISH_ROWS);
	flags[0] = 0;
	if (floats > 0) memcpy(state, f64_at(source, 0), sizeof(double) * floats);
	if (np < FISH_PARAMS) { deliver(out, types, items, 3); return; }
	const double *p = f64_at(params, 0);
	double seconds = p[0], clock = p[1], anchor[3] = { p[2], p[3], p[4] };
	V3 drift = v3((float)p[5], (float)p[6], (float)p[7]), current = v3((float)p[8], (float)p[9], (float)p[10]);
	V3 near_hull = v3((float)p[11], (float)p[12], (float)p[13]);
	double pace = p[14];
	V3 path = v3((float)p[15], (float)p[16], (float)p[17]);
	double deep = p[18], density = p[19];
	V3 camera = v3((float)p[20], (float)p[21], (float)p[22]);
	int64_t slots = (int64_t)p[23];
	double ground_size = p[78], local_share = p[79], barren = p[80];
	int64_t boxes = np > FISH_PARAMS ? (int64_t)p[FISH_PARAMS] : 0;
	if (boxes < 0 || np < FISH_PARAMS + 1 + boxes * 6) boxes = 0;
	if (slots > floats / FISH_SLOT) slots = floats / FISH_SLOT;
	if (slots > 128) slots = 128;
	for (int64_t slot = 0; slot < slots; slot++) {
		double *s = state + slot * FISH_SLOT;
		int kind = (int)s[0];
		if (kind < 0 || kind > 2) continue;
		V3 period = v3((float)p[24 + kind * 3], (float)p[25 + kind * 3], (float)p[26 + kind * 3]);
		V3 wander = v3((float)p[33 + kind * 3], (float)p[34 + kind * 3], (float)p[35 + kind * 3]);
		V3 home_at = v3((float)s[2], (float)s[3], (float)s[4]);
		V3 rate = v3((float)s[5], (float)s[6], (float)s[7]), phase = v3((float)s[8], (float)s[9], (float)s[10]);
		double radius = s[11];
		V3 offset_now = v3((float)s[15], (float)s[16], (float)s[17]);
		/* The home's offset from the hull, in doubles, then reduced to the
		 * block round it; which block it is picks the fish. */
		V3 home = v3_add(home_at, drift);
		float hv[3] = { home.x, home.y, home.z }, pv[3] = { period.x, period.y, period.z }, bv[3], rv[3];
		for (int axis = 0; axis < 3; axis++) {
			double offset = (double)hv[axis] - anchor[axis] + (double)pv[axis] * .5;
			bv[axis] = (float)floor(offset / pv[axis]);
			rv[axis] = (float)(fposmod_d(offset, pv[axis]) - (double)pv[axis] * .5);
		}
		V3 block = v3(bv[0], bv[1], bv[2]), reach = v3(rv[0], rv[1], rv[2]);
		/* Where the block's fish live in the open world, fixed for the block. */
		V3 ground = v3_sub(home_at, v3_mul(block, period));
		if (s[21] != block.x || s[22] != block.y || s[23] != block.z) {
			s[21] = block.x; s[22] = block.y; s[23] = block.z;
			for (int k = 0; k < 6; k++) s[15 + k] = 0;
			s[14] = 0;
			offset_now = v3(0, 0, 0);
			s[24] = fish_hash(block, slot, 7.7) < richness(ground.x, ground.z, ground_size, barren) * density ? 1.0 : 0.0;
		}
		double shift = fish_hash(block, slot, 3.1) * FISH_TAU;
		V3 angle = v3_add(v3_add(v3_scale(rate, (float)clock), phase), v3_scale(v3(1, 1, 1), (float)shift));
		V3 waves = v3((float)sin(angle.x), (float)sin(angle.y), (float)sin(angle.z));
		V3 centre = v3_add(v3_add(reach, v3_mul(wander, waves)), offset_now);
		/* Fade out before the block wraps to the other side of the hull. */
		double across = fmax(fabs((double)reach.x) / period.x, fabs((double)reach.z) / period.z);
		double edge = 1.0 - smoothstep_d(.36, .47, across);
		edge *= 1.0 - smoothstep_d(.33, .47, fabs((double)reach.y) / period.y);
		int shown = s[24] == 1.0 && edge > 0.0 && (double)v3_length(centre) < p[42 + kind] + radius + 2.0;
		if (!shown) {
			/* Nothing here is drawn: no flight, no station test, no row. */
			s[14] = 0; s[18] = 0; s[19] = 0; s[20] = 0; s[13] = 0;
			V3 seen = v3_add(centre, near_hull);
			s[26] = seen.x; s[27] = seen.y; s[28] = seen.z; s[29] = 0;
			if (s[25] != 0) { s[25] = 0; flags[0] = 1; }
			continue;
		}
		V3 swing = v3((float)cos(angle.x), (float)cos(angle.y), (float)cos(angle.z));
		V3 velocity = v3_add(v3_mul(v3_mul(wander, rate), swing), current);
		/* Fish that sense the hull coming, sooner the faster it is, turn and
		 * swim away from it, off its path, then calm down and drift home. */
		double apart = v3_length(centre);
		double alarm = s[14];
		if (apart < 8.0 + fmin(pace * .6, 18.0) + radius) alarm = 1.0;
		else alarm = move_toward_d(alarm, 0.0, seconds / 3.0);
		V3 dash = v3(0, 0, 0);
		if (alarm > 0.0 && apart > .001) {
			float a = (float)apart;
			V3 away = v3(centre.x / a, centre.y / a, centre.z / a);
			double ahead_of = fmax((double)v3_dot(away, path), 0.0);
			/* Vector3.UP.cross(path), to one side or the other. */
			V3 aside = v3_scale(v3(path.z, 0.0f * path.x - 0.0f * path.z, 0.0f * path.y - path.x), fish_hash(block, slot, 19.1) < .5 ? 1.0f : -1.0f);
			away = v3_add(away, v3_sub(v3_scale(v3_scale(aside, (float)ahead_of), .8f), v3_scale(v3_scale(path, (float)ahead_of), .6f)));
			away.y *= .5f;
			dash = v3_scale(v3_scale(v3_normalized(away), (float)s[12]), (float)alarm);
		}
		float weight = (float)(1.0 - exp(-seconds * 4.0));
		V3 flight = v3((float)s[18], (float)s[19], (float)s[20]);
		flight = v3(lerp_f(flight.x, dash.x, weight), lerp_f(flight.y, dash.y, weight), lerp_f(flight.z, dash.z, weight));
		V3 settle = alarm > 0.0 ? v3(0, 0, 0) : v3_scale(v3_limit(offset_now, .4f), -1.0f);
		V3 moved = v3_add(flight, settle);
		V3 offset_next = v3_limit(v3_add(offset_now, v3_scale(moved, (float)seconds)), (float)((double)period.x * .2));
		velocity = v3_add(velocity, moved);
		s[14] = alarm;
		s[15] = offset_next.x; s[16] = offset_next.y; s[17] = offset_next.z;
		s[18] = flight.x; s[19] = flight.y; s[20] = flight.z;
		/* From here on the centre is measured from the camera. */
		centre = v3_add(centre, near_hull);
		int clear = 1;
		V3 world = v3_add(camera, centre);
		for (int64_t b = 0; b < boxes; b++) {
			const double *q = p + FISH_PARAMS + 1 + b * 6;
			V3 nearest = v3(clamp_f(world.x, (float)q[0], (float)q[3]), clamp_f(world.y, (float)q[1], (float)q[4]), clamp_f(world.z, (float)q[2], (float)q[5]));
			V3 gap = v3_sub(nearest, world);
			if ((double)v3_dot(gap, gap) < (radius + 1.0) * (radius + 1.0)) { clear = 0; break; }
		}
		s[13] = move_toward_d(s[13], clear ? 0.0 : 1.0, seconds / .8);
		double presence = (1.0 - s[13]) * edge;
		double pick = fish_hash(block, slot, 11.3), species;
		if (pick < .1 + .4 * deep) species = p[69 + kind * 3 + (int)(pick * 97.0) % 3];
		else if (fish_hash(block, slot, 5.9) < local_share)
			species = p[45 + kind * 8 + (int)(ground_hash(floor(ground.x / ground_size), floor(ground.z / ground_size), kind * 7.3 + 5.1) * 8.0) % 8];
		else species = p[45 + kind * 8 + (int)(fish_hash(block, slot, 23.9) * 8.0) % 8];
		double grow = fish_hash(block, slot, 13.7);
		double size = kind == 2 ? lerp_d(.6, 1.6, grow) : lerp_d(.75, 1.35, grow);
		s[26] = centre.x; s[27] = centre.y; s[28] = centre.z; s[29] = presence;
		float *r = rows + slot * 16;
		r[0] = centre.x; r[1] = centre.y; r[2] = centre.z; r[3] = (float)presence;
		r[4] = velocity.x; r[5] = velocity.y; r[6] = velocity.z; r[7] = (float)radius;
		r[8] = (float)species; r[9] = (float)(shift * 7.0); r[10] = (float)alarm; r[11] = (float)p[42 + kind];
		r[12] = (float)size; r[13] = (float)fish_hash(block, slot, 17.3);
		double showing = presence > 0.0 ? 1.0 : 0.0;
		if (s[25] != showing) { s[25] = showing; flags[0] = 1; }
	}
	deliver(out, types, items, 3);
}

/* ------------------------------------------------------------ sprite_buffer */

/* A pool of camera-facing sprites (combat_effects.gd's bubbles), as one
 * MultiMesh buffer. Layouts at Accel.SPRITE_REQUEST in game/native/accel.gd. */
#define SPRITE_REQUEST 12
#define SPRITE_FLOATS 20

static void sprite_buffer(const Packed *requests, const Packed *params, ArrayBox *out) {
	int types[2] = { T_F32, T_F64 };
	Packed items[2];
	int64_t nq = size_of(T_F64, requests) / SPRITE_REQUEST, np = size_of(T_F64, params);
	const double *p = np > 0 ? f64_at(params, 0) : NULL;
	int64_t capacity = np >= 4 && p[3] > 0 ? (int64_t)p[3] : 0;
	make(T_F32, &items[0], capacity * SPRITE_FLOATS);
	make(T_F64, &items[1], 1);
	float *buffer = capacity > 0 ? f32_at(&items[0], 0) : NULL;
	if (buffer) memset(buffer, 0, sizeof(float) * capacity * SPRITE_FLOATS);
	V3 eye = np >= 3 ? v3((float)p[0], (float)p[1], (float)p[2]) : v3(0, 0, 0);
	const double *q = nq > 0 ? f64_at(requests, 0) : NULL;
	int64_t count = 0;
	for (int64_t r = 0; r < nq && count < capacity; r++, q += SPRITE_REQUEST) {
		V3 at = v3((float)q[0], (float)q[1], (float)q[2]);
		double diameter = q[3], age = q[4];
		if (q[11] == 1.0) {
			/* A bubble: dropped beyond 400 m, faded from 240 m. */
			V3 gap = v3_sub(eye, at);
			float d2 = v3_dot(gap, gap);
			if ((double)d2 > 160000) continue;
			double distance = sqrtf(d2);
			double visibility = (1.0 - smoothstep_d(240.0, 400.0, distance)) * smoothstep_d(0.0, .12, 1.0 - age);
			diameter = fmax(0.04, diameter);
			age = 1.0 - age * visibility;
		}
		float *o = buffer + count * SPRITE_FLOATS;
		o[0] = 1; o[3] = at.x; o[5] = 1; o[7] = at.y; o[10] = 1; o[11] = at.z;
		for (int k = 0; k < 4; k++) o[12 + k] = (float)q[7 + k];
		o[16] = (float)diameter;
		o[17] = (float)(age < 0 ? 0 : (age > 1 ? 1 : age));
		o[18] = (float)q[5];
		o[19] = (float)q[6];
		count++;
	}
	f64_mut(&items[1], 0)[0] = (double)count;
	deliver(out, types, items, 2);
}

/* ------------------------------------------------------------ wake_update */

/* The player's engine wash: its bubbles drift and age, the engines emit new
 * ones, and those in sight become sprite requests. Layouts at
 * Accel.WAKE_PARTICLE. Positions are kept in single precision, as the
 * GDScript twin's Vector3s are. */
#define WAKE_PARTICLE 10
#define WAKE_PARAMS 23
#define WAKE_LIFE 2.4

/* A growable array of doubles. */
typedef struct { double *data; int64_t size, capacity; } Doubles;
static int doubles_push(Doubles *d, const double *values, int64_t n) {
	if (d->size + n > d->capacity) {
		int64_t want = d->capacity ? d->capacity * 2 : 256;
		while (want < d->size + n) want *= 2;
		double *grown = (double *)realloc(d->data, sizeof(double) * want);
		if (!grown) return 0;
		d->data = grown; d->capacity = want;
	}
	memcpy(d->data + d->size, values, sizeof(double) * n);
	d->size += n;
	return 1;
}
/* A packed array holding a copy of the doubles, which are freed. */
static void doubles_deliver(Doubles *d, Packed *p) {
	make(T_F64, p, d->size);
	if (d->size > 0) memcpy(f64_mut(p, 0), d->data, sizeof(double) * d->size);
	free(d->data);
	d->data = NULL; d->size = d->capacity = 0;
}

static void wake_update(const Packed *source, const Packed *params, ArrayBox *out) {
	int types[3] = { T_F64, T_F64, T_F64 };
	Packed items[3];
	Doubles state = { 0 }, requests = { 0 };
	int64_t floats = size_of(T_F64, source), np = size_of(T_F64, params);
	const double *p = np > 0 ? f64_at(params, 0) : NULL;
	double timer = np > 5 ? p[5] : 0, serial = np > 6 ? p[6] : 0;
	int64_t outlets = np >= WAKE_PARAMS ? (int64_t)p[22] : 0;
	if (outlets < 0 || np < WAKE_PARAMS + outlets * 6) outlets = 0;
	if (np >= WAKE_PARAMS) {
		double dt = p[0];
		V3 anchor = v3((float)p[7], (float)p[8], (float)p[9]), eye = v3((float)p[10], (float)p[11], (float)p[12]);
		V3 bx = v3((float)p[13], (float)p[14], (float)p[15]), by = v3((float)p[16], (float)p[17], (float)p[18]);
		V3 bz = v3((float)p[19], (float)p[20], (float)p[21]);
		const double *s = floats > 0 ? f64_at(source, 0) : NULL;
		/* Every bubble rises and drifts on; the old ones are gone. */
		for (int64_t i = 0; i + WAKE_PARTICLE <= floats; i += WAKE_PARTICLE) {
			double age = s[i + 6] + dt;
			if (age >= WAKE_LIFE) continue;
			V3 velocity = v3((float)s[i + 3], (float)s[i + 4], (float)s[i + 5]);
			V3 at = v3_add(v3((float)s[i], (float)s[i + 1], (float)s[i + 2]), v3_scale(velocity, (float)dt));
			double kept[WAKE_PARTICLE] = { at.x, at.y, at.z, s[i + 3], s[i + 4], s[i + 5], age, s[i + 7], s[i + 8], s[i + 9] };
			doubles_push(&state, kept, WAKE_PARTICLE);
		}
		if (p[1] > 0.0) {
			double power = p[3];
			int boosting = p[4] > 0.0;
			double interval = boosting ? .012 : lerp_d(.24, .035, power);
			timer = fmin(timer + dt, interval * 8);
			while (timer >= interval) {
				timer -= interval;
				for (int64_t side = 0; side < outlets; side++) {
					const double *o = p + WAKE_PARAMS + side * 3, *b = p + WAKE_PARAMS + outlets * 3 + side * 3;
					double share = 1.0 - timer / dt;
					float w = (float)(share < 0 ? 0 : (share > 1 ? 1 : share));
					V3 from = v3((float)b[0], (float)b[1], (float)b[2]), to = v3((float)o[0], (float)o[1], (float)o[2]);
					V3 at = v3(lerp_f(from.x, to.x, w), lerp_f(from.y, to.y, w), lerp_f(from.z, to.z, w));
					/* Deterministic turbulence is sampled once at birth. */
					double phase = serial * 2.399963;
					V3 scatter = v3_add(v3_scale(bx, (float)cos(phase)), v3_scale(by, (float)sin(phase)));
					double size = .16 + .22 * (sin(phase * 1.7) * .5 + .5);
					V3 born = v3_add(at, v3_scale(scatter, boosting ? .38f : .22f));
					V3 velocity = v3_add(v3_add(v3_scale(bz, (float)(boosting ? 18.0 : 3 + power * 4)), v3_scale(scatter, boosting ? 1.4f : .85f)), v3(0, .9f, 0));
					double particle[WAKE_PARTICLE] = { born.x, born.y, born.z, velocity.x, velocity.y, velocity.z, 0.0, power, size * (boosting ? 2.8 : 1.0), boosting ? 1.0 : 0.0 };
					doubles_push(&state, particle, WAKE_PARTICLE);
					serial += 1;
				}
			}
		}
		if (p[2] > 0.0) {
			for (int64_t i = 0; i + WAKE_PARTICLE <= state.size; i += WAKE_PARTICLE) {
				const double *q = state.data + i;
				double age = q[6] / WAKE_LIFE;
				int boosted = q[9] > 0.0;
				double opacity = smoothstep_d(0.0, .02, age) * pow(1.0 - age, 1.4) * (boosted ? 1.0 : lerp_d(.28, .8, q[7]));
				V3 at = v3_sub(v3((float)q[0], (float)q[1], (float)q[2]), anchor);
				double distance = v3_length(v3_sub(eye, at));
				opacity *= smoothstep_d(4.0, 12.0, distance) * (1.0 - smoothstep_d(240.0, 400.0, distance));
				if (opacity <= .001) continue;
				/* eefaff boosted, c4e3e9 cruising, as Color() stores them. */
				float r = boosted ? 238.0f / 255.0f : 196.0f / 255.0f;
				float g = boosted ? 250.0f / 255.0f : 227.0f / 255.0f;
				float bl = boosted ? 1.0f : 233.0f / 255.0f;
				double request[SPRITE_REQUEST] = { at.x, at.y, at.z, q[8] * (1.0 + age * 1.8), 1.0 - opacity, boosted ? 3 : 2, 0.0, r, g, bl, 1.0, 0.0 };
				doubles_push(&requests, request, SPRITE_REQUEST);
			}
		}
	}
	doubles_deliver(&state, &items[0]);
	doubles_deliver(&requests, &items[1]);
	make(T_F64, &items[2], 2);
	double *flags = f64_mut(&items[2], 0);
	flags[0] = timer; flags[1] = serial;
	deliver(out, types, items, 3);
}

/* ------------------------------------------------------------ surface maps */

/* The material hints imported_surface.gd infers from a colour atlas. The
 * atlas arrives as its RGBA8 bytes carried in a PackedFloat64Array (eight
 * bytes a number, never read as numbers). Layouts at Accel.surface_luma. */

static const uint8_t *pixel_bytes(const Packed *data, int64_t pixels) {
	int64_t bytes = size_of(T_F64, data) * 8;
	if (pixels <= 0 || bytes < pixels * 4) return NULL;
	return (const uint8_t *)f64_at(data, 0);
}
static float channel(uint8_t value) { return (float)(value / 255.0); }
static double texel_luma(const uint8_t *c) {
	return (double)channel(c[0]) * .2126 + (double)channel(c[1]) * .7152 + (double)channel(c[2]) * .0722;
}

static void surface_luma(const Packed *data, const Packed *params, ArrayBox *out) {
	int types[1] = { T_F32 };
	Packed items[1];
	int64_t np = size_of(T_F64, params);
	const double *p = np > 0 ? f64_at(params, 0) : NULL;
	int64_t w = np >= 2 ? (int64_t)p[0] : 0, h = np >= 2 ? (int64_t)p[1] : 0;
	const uint8_t *px = w > 0 && h > 0 ? pixel_bytes(data, w * h) : NULL;
	make(T_F32, &items[0], px ? w * h : 0);
	if (px) {
		float *luma = f32_at(&items[0], 0);
		for (int64_t i = 0; i < w * h; i++) luma[i] = (float)texel_luma(px + i * 4);
	}
	deliver(out, types, items, 1);
}

/* A 3x3 box filter, the edges clamped. data: the floats' bits; params: w, h. */
static void box_filter(const Packed *data, const Packed *params, ArrayBox *out) {
	int types[1] = { T_F32 };
	Packed items[1];
	int64_t np = size_of(T_F64, params);
	const double *p = np > 0 ? f64_at(params, 0) : NULL;
	int64_t w = np >= 2 ? (int64_t)p[0] : 0, h = np >= 2 ? (int64_t)p[1] : 0;
	int64_t bytes = size_of(T_F64, data) * 8;
	const float *in = w > 0 && h > 0 && bytes >= w * h * 4 ? (const float *)f64_at(data, 0) : NULL;
	make(T_F32, &items[0], in ? w * h : 0);
	if (in) {
		float *filtered = f32_at(&items[0], 0);
		for (int64_t y = 0; y < h; y++)
			for (int64_t x = 0; x < w; x++) {
				double value = 0.0;
				for (int64_t oy = -1; oy <= 1; oy++)
					for (int64_t ox = -1; ox <= 1; ox++) {
						int64_t sx = x + ox < 0 ? 0 : (x + ox > w - 1 ? w - 1 : x + ox);
						int64_t sy = y + oy < 0 ? 0 : (y + oy > h - 1 ? h - 1 : y + oy);
						value += (double)in[sy * w + sx] / 9.0;
					}
				filtered[y * w + x] = (float)value;
			}
	}
	deliver(out, types, items, 1);
}

/* params: w, h, the atlas's own size (2), then the relief's floats' bits.
 * Returns the hints as RGBA floats, w*h*4. */
static void surface_compose(const Packed *data, const Packed *params, ArrayBox *out) {
	int types[1] = { T_F32 };
	Packed items[1];
	int64_t np = size_of(T_F64, params);
	const double *p = np > 0 ? f64_at(params, 0) : NULL;
	int64_t w = np >= 4 ? (int64_t)p[0] : 0, h = np >= 4 ? (int64_t)p[1] : 0;
	int64_t count = w * h;
	const uint8_t *px = w > 0 && h > 0 && (np - 4) * 2 >= count ? pixel_bytes(data, count) : NULL;
	uint8_t *candidates = px ? (uint8_t *)calloc(count, 1) : NULL;
	uint8_t *lights = px ? (uint8_t *)calloc(count, 1) : NULL;
	uint8_t *visited = px ? (uint8_t *)calloc(count, 1) : NULL;
	int64_t *component = px ? (int64_t *)malloc(sizeof(int64_t) * count) : NULL;
	float *luma = px ? (float *)malloc(sizeof(float) * count) : NULL;
	int ok = px && candidates && lights && visited && component && luma;
	make(T_F32, &items[0], ok ? count * 4 : 0);
	if (ok) {
		const float *relief = (const float *)(p + 4);
		float aw = (float)p[2], ah = (float)p[3];
		for (int64_t i = 0; i < count; i++) {
			const uint8_t *c = px + i * 4;
			double r = channel(c[0]), g = channel(c[1]), b = channel(c[2]), a = channel(c[3]);
			luma[i] = (float)texel_luma(c);
			candidates[i] = a > .5 && r > .45 && r - b > .08 && g - b > .05 && g > r * .65;
		}
		/* Broad painted panels are not lamps: only small, compact warm islands. */
		int64_t most = 12 > count / 256 ? 12 : count / 256;
		int64_t shorter = w < h ? w : h, widest = 6 > shorter / 10 ? 6 : shorter / 10;
		for (int64_t first = 0; first < count; first++) {
			if (!candidates[first] || visited[first]) continue;
			int64_t size = 0, cursor = 0;
			component[size++] = first; visited[first] = 1;
			int64_t lx = first % w, ly = first / w, hx = lx, hy = ly;
			while (cursor < size) {
				int64_t i = component[cursor++], x = i % w, y = i / w;
				if (x < lx) lx = x; if (y < ly) ly = y; if (x > hx) hx = x; if (y > hy) hy = y;
				const int64_t steps[4][2] = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } };
				for (int k = 0; k < 4; k++) {
					int64_t nx = x + steps[k][0], ny = y + steps[k][1];
					if (nx < 0 || nx >= w || ny < 0 || ny >= h) continue;
					int64_t next = ny * w + nx;
					if (candidates[next] && !visited[next]) { visited[next] = 1; component[size++] = next; }
				}
			}
			int64_t ex = hx - lx + 1, ey = hy - ly + 1;
			if (size <= most && (ex > ey ? ex : ey) <= widest)
				for (int64_t k = 0; k < size; k++) lights[component[k]] = 1;
		}
		float *result = f32_at(&items[0], 0);
		for (int64_t y = 0; y < h; y++)
			for (int64_t x = 0; x < w; x++) {
				int64_t i = y * w + x;
				const uint8_t *c = px + i * 4;
				float r = channel(c[0]), g = channel(c[1]), b = channel(c[2]);
				float hi = r > g ? (r > b ? r : b) : (g > b ? g : b);
				float lo = r < g ? (r < b ? r : b) : (g < b ? g : b);
				double saturation = (double)hi - (double)lo;
				double roughness = .68 - (double)luma[i] * .16 + saturation * .18;
				roughness = roughness < .48 ? .48 : (roughness > .82 ? .82 : roughness);
				/* The original cockpit pane, at the imported atlas's scale. */
				float ux = (((float)x + .5f) * aw) / (float)w - .5f;
				float uy = (((float)y + .5f) * ah) / (float)h - .5f;
				double glass = (ux >= 50 && ux <= 59 && uy >= 99 && uy <= 108) ? 1.0 - smoothstep_d(.10, .24, luma[i]) : 0.0;
				double light = lights[i];
				double blurred = relief[i];
				result[i * 4] = (float)(blurred + light * (.5 - blurred));
				result[i * 4 + 1] = (float)roughness;
				result[i * 4 + 2] = (float)(light * smoothstep_d(.35, .8, luma[i]));
				result[i * 4 + 3] = (float)glass;
			}
	}
	free(candidates); free(lights); free(visited); free(component); free(luma);
	deliver(out, types, items, 1);
}

/* ------------------------------------------------------------ model meshes */

/* An imported model's corners as Godot vertex arrays (model_library.gd's
 * mesh_for), and its bones' bounds (data). Points go from the game's frame to
 * Godot's (y and z turned round) and from centimetres to metres, in single
 * precision as Vector3 does. Layouts at Accel.MESH_HEADER. */
#define MESH_HEADER 4
#define MODEL_UNIT 0.01f

static V3 model_point(const double *v) {
	return v3((float)v[0] * MODEL_UNIT, -(float)v[1] * MODEL_UNIT, -(float)v[2] * MODEL_UNIT);
}

static void mesh_arrays(const Packed *vertices, const Packed *params, ArrayBox *out) {
	int types[5] = { T_V3, T_V3, T_V2, T_V2, T_COLOR };
	Packed items[5];
	int64_t nv_floats = size_of(T_F64, vertices), np = size_of(T_F64, params);
	const double *p = np > 0 ? f64_at(params, 0) : NULL;
	int64_t nv = np >= MESH_HEADER ? (int64_t)p[0] : 0, normals = np >= MESH_HEADER ? (int64_t)p[1] : 0;
	int64_t corners = np >= MESH_HEADER ? (int64_t)p[2] : 0, bones = np >= MESH_HEADER ? (int64_t)p[3] : 0;
	if (nv < 0 || normals < 0 || corners < 0 || bones < 0 || np < MESH_HEADER + bones + normals + corners * 6 || nv_floats < nv * 3) corners = 0;
	for (int i = 0; i < 5; i++) make(types[i], &items[i], corners);
	if (corners > 0) {
		const double *v = f64_at(vertices, 0);
		const double *counts = p + MESH_HEADER, *normal = counts + bones, *index = normal + normals, *attributes = index + corners;
		/* Each vertex's bone, from the bones' vertex counts in order. */
		int32_t *owner = (int32_t *)calloc(nv > 0 ? nv : 1, sizeof(int32_t));
		int64_t cursor = 0;
		for (int64_t b = 0; b < bones && owner; b++)
			for (int64_t k = 0; k < (int64_t)counts[b] && cursor < nv; k++) owner[cursor++] = (int32_t)b;
		float *verts = (float *)v3_at(&items[0], 0), *norms = (float *)v3_at(&items[1], 0);
		float *uvs = (float *)v2_at(&items[2], 0), *segments = (float *)v2_at(&items[3], 0);
		float *colours = (float *)color_at(&items[4], 0);
		for (int64_t j = 0; j < corners; j++) {
			int64_t i = (int64_t)index[j];
			const double *a = attributes + j * 5;
			V3 at = i >= 0 && i < nv ? model_point(v + i * 3) : v3(0, 0, 0);
			V3 n = normals > i * 3 + 2 && i >= 0 ? v3_normalized(model_point(normal + i * 3)) : v3(0, 1, 0);
			verts[j * 3] = at.x; verts[j * 3 + 1] = at.y; verts[j * 3 + 2] = at.z;
			norms[j * 3] = n.x; norms[j * 3 + 1] = n.y; norms[j * 3 + 2] = n.z;
			uvs[j * 2] = (float)a[0]; uvs[j * 2 + 1] = (float)a[1];
			segments[j * 2] = owner && i >= 0 && i < nv ? (float)owner[i] : 0.0f; segments[j * 2 + 1] = 0;
			colours[j * 4] = (float)(a[0] / 255.0); colours[j * 4 + 1] = (float)(a[1] / 255.0);
			colours[j * 4 + 2] = (float)(a[2] / 255.0); colours[j * 4 + 3] = 1;
		}
		free(owner);
	}
	deliver(out, types, items, 5);
}

/* params: each bone's vertex count. Returns, per bone, whether it has any
 * vertex, then its box's position (3) and size (3), grown as AABB.expand
 * grows one. */
static void bone_bounds(const Packed *vertices, const Packed *params, ArrayBox *out) {
	int types[1] = { T_F64 };
	Packed items[1];
	int64_t nv = size_of(T_F64, vertices) / 3, bones = size_of(T_F64, params);
	make(T_F64, &items[0], bones * 7);
	if (bones > 0) {
		const double *v = nv > 0 ? f64_at(vertices, 0) : NULL, *counts = f64_at(params, 0);
		double *result = f64_mut(&items[0], 0);
		int64_t cursor = 0;
		for (int64_t b = 0; b < bones; b++) {
			int64_t n = (int64_t)counts[b];
			V3 position = v3(0, 0, 0), size = v3(0, 0, 0);
			for (int64_t k = 0; k < n && cursor < nv; k++, cursor++) {
				V3 at = model_point(v + cursor * 3);
				if (k == 0) { position = at; size = v3(0, 0, 0); continue; }
				V3 begin = position, end = v3_add(position, size);
				if (at.x < begin.x) begin.x = at.x; if (at.y < begin.y) begin.y = at.y; if (at.z < begin.z) begin.z = at.z;
				if (at.x > end.x) end.x = at.x; if (at.y > end.y) end.y = at.y; if (at.z > end.z) end.z = at.z;
				position = begin; size = v3_sub(end, begin);
			}
			double *r = result + b * 7;
			r[0] = n > 0; r[1] = position.x; r[2] = position.y; r[3] = position.z; r[4] = size.x; r[5] = size.y; r[6] = size.z;
		}
	}
	deliver(out, types, items, 1);
}

/* ------------------------------------------------------------ binding */

enum { M_TRAIL_MESH, M_FISH_UPDATE, M_SPRITE_BUFFER, M_WAKE_UPDATE, M_SURFACE_LUMA, M_BOX_FILTER, M_SURFACE_COMPOSE, M_MESH_ARRAYS, M_BONE_BOUNDS, M_COUNT };
static const char *METHOD_NAMES[M_COUNT] = { "trail_mesh", "fish_update", "sprite_buffer", "wake_update", "surface_luma", "box_filter", "surface_compose", "mesh_arrays", "bone_bounds" };

static void run(int method, const Packed *data, const Packed *params, ArrayBox *out) {
	switch (method) {
	case M_TRAIL_MESH: trail_mesh(data, params, out); break;
	case M_FISH_UPDATE: fish_update(data, params, out); break;
	case M_SPRITE_BUFFER: sprite_buffer(data, params, out); break;
	case M_WAKE_UPDATE: wake_update(data, params, out); break;
	case M_SURFACE_LUMA: surface_luma(data, params, out); break;
	case M_BOX_FILTER: box_filter(data, params, out); break;
	case M_SURFACE_COMPOSE: surface_compose(data, params, out); break;
	case M_MESH_ARRAYS: mesh_arrays(data, params, out); break;
	case M_BONE_BOUNDS: bone_bounds(data, params, out); break;
	}
}

/* ptrcall passes the values themselves; `ret` holds a constructed Array. */
static void ptrcall(void *method, GDExtensionClassInstancePtr instance, const GDExtensionConstTypePtr *args, GDExtensionTypePtr ret) {
	(void)instance;
	run((int)(intptr_t)method, (const Packed *)args[0], (const Packed *)args[1], (ArrayBox *)ret);
}

/* call passes Variants. */
static void call(void *method, GDExtensionClassInstancePtr instance, const GDExtensionConstVariantPtr *args, GDExtensionInt count, GDExtensionVariantPtr ret, GDExtensionCallError *error) {
	(void)instance;
	error->error = GDEXTENSION_CALL_OK;
	if (count != 2) {
		error->error = count < 2 ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;
		error->expected = 2;
		return;
	}
	for (int i = 0; i < 2; i++) {
		if (variant_get_type(args[i]) != GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY) {
			error->error = GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
			error->argument = i;
			error->expected = GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY;
			return;
		}
	}
	Packed data, params;
	ArrayBox result;
	f64_from_variant(&data, (GDExtensionVariantPtr)args[0]);
	f64_from_variant(&params, (GDExtensionVariantPtr)args[1]);
	array_new(&result, NULL);
	run((int)(intptr_t)method, &data, &params, &result);
	variant_from_array(ret, &result);
	array_free(&result);
	packed_free[T_F64](&data);
	packed_free[T_F64](&params);
}

static Name class_name, parent_name, empty_name;
static Text empty_text;

static GDExtensionPropertyInfo info(GDExtensionVariantType type, Name *name) {
	GDExtensionPropertyInfo p;
	p.type = type;
	p.name = name;
	p.class_name = &empty_name;
	p.hint = 0;
	p.hint_string = &empty_text;
	p.usage = 6; /* PROPERTY_USAGE_DEFAULT */
	return p;
}

static void add_method(int m) {
	Name method, data_name, params_name;
	string_name_new(&method, METHOD_NAMES[m], 0);
	string_name_new(&data_name, "data", 0);
	string_name_new(&params_name, "params", 0);
	GDExtensionPropertyInfo args[2] = {
		info(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY, &data_name),
		info(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY, &params_name),
	};
	GDExtensionClassMethodArgumentMetadata meta[2] = { GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE, GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE };
	GDExtensionPropertyInfo ret_info = info(GDEXTENSION_VARIANT_TYPE_ARRAY, &empty_name);
	GDExtensionClassMethodInfo mi;
	memset(&mi, 0, sizeof(mi));
	mi.name = &method;
	mi.method_userdata = (void *)(intptr_t)m;
	mi.call_func = call;
	mi.ptrcall_func = ptrcall;
	mi.method_flags = GDEXTENSION_METHOD_FLAG_STATIC;
	mi.has_return_value = 1;
	mi.return_value_info = &ret_info;
	mi.return_value_metadata = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
	mi.argument_count = 2;
	mi.arguments_info = args;
	mi.arguments_metadata = meta;
	register_method(library, &class_name, &mi);
	string_name_free(&method);
	string_name_free(&data_name);
	string_name_free(&params_name);
}

static void free_instance(void *userdata, GDExtensionClassInstancePtr instance) {
	(void)userdata;
	(void)instance;
}

static void initialize(void *userdata, GDExtensionInitializationLevel level) {
	(void)userdata;
	if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
	string_name_new(&class_name, "AbyssalAccel", 0);
	string_name_new(&parent_name, "Object", 0);
	string_name_new(&empty_name, "", 0);
	string_new(&empty_text, "");
	GDExtensionClassCreationInfo6 ci;
	memset(&ci, 0, sizeof(ci));
	ci.is_abstract = 1;
	ci.is_exposed = 1;
	ci.free_instance_func = free_instance;
	register_class(library, &class_name, &parent_name, &ci);
	for (int m = 0; m < M_COUNT; m++) add_method(m);
}

static void deinitialize(void *userdata, GDExtensionInitializationLevel level) {
	(void)userdata;
	if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
	unregister_class(library, &class_name);
	string_name_free(&class_name);
	string_name_free(&parent_name);
	string_name_free(&empty_name);
	string_free(&empty_text);
}

#define LOAD(var, type, name) var = (type)get_proc(name); if (!var) return 0

AB_EXPORT GDExtensionBool abyssal_accel_init(GDExtensionInterfaceGetProcAddress p_get_proc_address, GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	get_proc = p_get_proc_address;
	library = p_library;
	LOAD(variant_get_type, GDExtensionInterfaceVariantGetType, "variant_get_type");
	LOAD(string_name_new, GDExtensionInterfaceStringNameNewWithLatin1Chars, "string_name_new_with_latin1_chars");
	LOAD(string_new, GDExtensionInterfaceStringNewWithLatin1Chars, "string_new_with_latin1_chars");
	LOAD(register_class, GDExtensionInterfaceClassdbRegisterExtensionClass6, "classdb_register_extension_class6");
	LOAD(register_method, GDExtensionInterfaceClassdbRegisterExtensionClassMethod, "classdb_register_extension_class_method");
	LOAD(unregister_class, GDExtensionInterfaceClassdbUnregisterExtensionClass, "classdb_unregister_extension_class");
	LOAD(f64_at, GDExtensionInterfacePackedFloat64ArrayOperatorIndexConst, "packed_float64_array_operator_index_const");
	LOAD(f64_mut, GDExtensionInterfacePackedFloat64ArrayOperatorIndex, "packed_float64_array_operator_index");
	LOAD(f32_at, GDExtensionInterfacePackedFloat32ArrayOperatorIndex, "packed_float32_array_operator_index");
	LOAD(v2_at, GDExtensionInterfacePackedVector2ArrayOperatorIndex, "packed_vector2_array_operator_index");
	LOAD(v3_at, GDExtensionInterfacePackedVector3ArrayOperatorIndex, "packed_vector3_array_operator_index");
	LOAD(color_at, GDExtensionInterfacePackedColorArrayOperatorIndex, "packed_color_array_operator_index");
	LOAD(i32_at, GDExtensionInterfacePackedInt32ArrayOperatorIndex, "packed_int32_array_operator_index");
	LOAD(array_at, GDExtensionInterfaceArrayOperatorIndex, "array_operator_index");
	GDExtensionInterfaceVariantGetPtrConstructor get_constructor;
	GDExtensionInterfaceVariantGetPtrDestructor get_destructor;
	GDExtensionInterfaceVariantGetPtrBuiltinMethod get_method;
	GDExtensionInterfaceGetVariantToTypeConstructor get_to_type;
	GDExtensionInterfaceGetVariantFromTypeConstructor get_from_type;
	LOAD(get_constructor, GDExtensionInterfaceVariantGetPtrConstructor, "variant_get_ptr_constructor");
	LOAD(get_destructor, GDExtensionInterfaceVariantGetPtrDestructor, "variant_get_ptr_destructor");
	LOAD(get_method, GDExtensionInterfaceVariantGetPtrBuiltinMethod, "variant_get_ptr_builtin_method");
	LOAD(get_to_type, GDExtensionInterfaceGetVariantToTypeConstructor, "get_variant_to_type_constructor");
	LOAD(get_from_type, GDExtensionInterfaceGetVariantFromTypeConstructor, "get_variant_from_type_constructor");
	Name size_name, resize_name;
	string_name_new(&size_name, "size", 0);
	string_name_new(&resize_name, "resize", 0);
	int ok = 1;
	for (int t = 0; t < T_COUNT; t++) {
		packed_new[t] = get_constructor(PACKED_TYPES[t], 0);
		packed_free[t] = get_destructor(PACKED_TYPES[t]);
		/* Every packed array's size() and resize(int) share these hashes. */
		packed_size[t] = get_method(PACKED_TYPES[t], &size_name, 3173160232);
		packed_resize[t] = get_method(PACKED_TYPES[t], &resize_name, 848867239);
		variant_from_packed[t] = get_from_type(PACKED_TYPES[t]);
		ok = ok && packed_new[t] && packed_free[t] && packed_size[t] && packed_resize[t] && variant_from_packed[t];
	}
	array_new = get_constructor(GDEXTENSION_VARIANT_TYPE_ARRAY, 0);
	array_free = get_destructor(GDEXTENSION_VARIANT_TYPE_ARRAY);
	array_resize = get_method(GDEXTENSION_VARIANT_TYPE_ARRAY, &resize_name, 848867239);
	string_name_free = get_destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
	string_free = get_destructor(GDEXTENSION_VARIANT_TYPE_STRING);
	string_name_free(&size_name);
	string_name_free(&resize_name);
	f64_from_variant = get_to_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);
	variant_from_array = get_from_type(GDEXTENSION_VARIANT_TYPE_ARRAY);
	if (!ok || !array_new || !array_free || !array_resize || !string_name_free || !string_free || !f64_from_variant || !variant_from_array)
		return 0;
	r_initialization->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	r_initialization->userdata = NULL;
	r_initialization->initialize = initialize;
	r_initialization->deinitialize = deinitialize;
	return 1;
}
