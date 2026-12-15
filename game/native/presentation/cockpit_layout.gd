extends RefCounted
## Pilot positions in the hull's local frame, estimated from the forward
## glazing clusters. The pilot can sit under a long, sloping windscreen.
## Pontos is piloted from its raised starboard bridge, not the bow lamps.
enum { INO, OKEANOS, TRIOPS, DAGON, DERKETO, NYMPHE, TITAN, HYPERION, PONTOS, LIR, AQUARIUS }
# Common fittings are built in workbench units. Keep the pressure shell
# in hull metres, including on the narrow, low-profile bridges.
const FIT := [1.,.92,.59,.56,1.,.69,.75,.66,.54,.43,1.]
const EYES := [
	Vector3(0, 0.84, -1.25),
	Vector3(0, 0.85, -7.72),
	Vector3(0, 0.31, -5.13),
	Vector3(0, 0.22, -5.32),
	Vector3(-0.045, 0.04, -3.6),
	Vector3(-0.02, -0.44, -7.32),
	Vector3(0, 2.15, -16.83),
	Vector3(0, 0.69, 1.42),
	Vector3(3.875, 1.8, -3.94),
	Vector3(-0.03, 1.32, -8.25),
	Vector3(0, 1.19, -3.65),
]
# Paint, collar trim and phosphor. Lamps retain the fleet's amber tint.
const FINISHES := [
	["525957","308b9b","a7dae1"], ["405966","b68043","a9eee2"],
	["696e65","c25931","ffcb88"], ["464449","a73b2b","ffb783"],
	["606251","cb9753","e2e8ad"], ["35525a","45c1b1","9fffea"],
	["615d50","dda238","ffc471"], ["354554","5988b2","95d9ff"],
	["4f605d","acc6be","bffbe0"], ["494653","ad7052","ffd0ac"],
	["747d82","518aaa","b1deff"]
]
const BREAKERS := [5,7,3,4,2,5,0,1,6,3,7]

# Indexed hull-space glazing in metres after bone transforms.
# Only actual folds receive posts. Triangle diagonals stay clear.
static func bridge(id: int) -> Dictionary:
	match id:
		OKEANOS:
			return {
				"vertices":[
					Vector3(-1.71, 0.0, -7.08),
					Vector3(-1.06, 0.0, -9.7),
					Vector3(-0.85, 1.37, -7.42),
					Vector3(-0.64, 0.96, -9.6),
					Vector3(-0.6, 0.0, -10.99),
					Vector3(0.0, 0.0, -11.27),
					Vector3(0.0, 1.23, -9.76),
					Vector3(0.0, 1.85, -7.51),
					Vector3(0.6, 0.0, -10.99),
					Vector3(0.64, 0.96, -9.6),
					Vector3(0.85, 1.37, -7.42),
					Vector3(1.06, 0.0, -9.7),
					Vector3(1.71, 0.0, -7.08),
				],
				"triangles":[3, 1, 4, 6, 3, 4, 6, 4, 5, 3, 2, 0, 3, 0, 1, 9, 8, 11, 8, 9, 6, 6, 5, 8, 12, 10, 9, 9, 11, 12, 3, 6, 2, 2, 6, 7, 7, 6, 10, 10, 6, 9],
				"posts":[2, 3, 3, 6, 6, 9, 9, 10, 1, 3, 9, 11, 3, 4, 8, 9],
			}
		TRIOPS:
			return {
				"vertices":[
					Vector3(-1.69, 0.25, -4.73),
					Vector3(-1.27, 0.13, -6.38),
					Vector3(-0.92, 0.74, -4.58),
					Vector3(-0.81, 0.62, -5.55),
					Vector3(0.0, -0.31, -8.21),
					Vector3(0.0, 0.74, -4.58),
					Vector3(0.81, 0.62, -5.55),
					Vector3(0.92, 0.74, -4.58),
					Vector3(1.28, 0.13, -6.38),
					Vector3(1.69, 0.25, -4.73),
				],
				"triangles":[6, 5, 3, 2, 3, 5, 3, 4, 6, 4, 8, 6, 4, 3, 1, 5, 6, 7, 6, 8, 7, 7, 8, 9, 2, 0, 3, 3, 0, 1],
				"posts":[6, 4, 3, 4, 6, 8, 3, 1],
			}
		DAGON:
			return {
				"vertices":[
					Vector3(-0.66, 0.7, -5.66),
					Vector3(-0.62, -0.1, -5.49),
					Vector3(-0.29, -0.75, -6.55),
					Vector3(-0.29, 0.45, -7.06),
					Vector3(0.0, -0.73, -6.88),
					Vector3(0.0, 0.36, -7.64),
					Vector3(0.0, 1.42, -5.52),
					Vector3(0.29, -0.75, -6.55),
					Vector3(0.29, 0.45, -7.06),
					Vector3(0.62, -0.1, -5.49),
					Vector3(0.66, 0.7, -5.66),
				],
				"triangles":[3, 2, 4, 3, 4, 5, 3, 5, 6, 3, 6, 0, 8, 5, 4, 8, 4, 7, 8, 10, 6, 8, 6, 5, 0, 1, 3, 3, 1, 2, 10, 8, 9, 9, 8, 7],
				"posts":[3, 5, 5, 8, 0, 3, 8, 10],
			}
		DERKETO:
			return {
				"vertices":[
					Vector3(-1.93, -0.54, -4.93),
					Vector3(-1.93, 0.28, -4.93),
					Vector3(-1.3, 0.7, -3.17),
					Vector3(-0.67, -0.54, -5.62),
					Vector3(-0.67, 0.28, -5.62),
					Vector3(-0.33, 2.84, -4.93),
					Vector3(0.24, 2.84, -4.93),
					Vector3(0.58, -0.54, -5.62),
					Vector3(0.58, 0.28, -5.62),
					Vector3(1.21, 0.7, -3.17),
					Vector3(1.83, -0.54, -4.93),
					Vector3(1.83, 0.28, -4.93),
				],
				"triangles":[5, 1, 4, 9, 6, 11, 8, 7, 10, 8, 10, 11, 4, 3, 7, 4, 7, 8, 1, 0, 3, 1, 3, 4, 2, 1, 5, 6, 8, 11, 5, 4, 8, 5, 8, 6],
				"posts":[5, 4, 6, 8, 1, 4, 4, 8, 8, 11, 4, 3, 8, 7],
			}
		NYMPHE:
			return {
				"vertices":[
					Vector3(-0.9, -1.06, -8.99),
					Vector3(-0.9, -0.09, -8.28),
					Vector3(-0.02, -1.06, -9.52),
					Vector3(-0.02, 0.14, -8.56),
					Vector3(-0.02, 0.47, -6.25),
					Vector3(0.86, -1.06, -8.99),
					Vector3(0.86, -0.09, -8.28),
				],
				"triangles":[2, 1, 0, 1, 3, 4, 2, 3, 1, 6, 2, 5, 6, 3, 2, 6, 4, 3],
				"posts":[1, 3, 3, 6],
			}
		TITAN:
			return {
				"vertices":[
					Vector3(-1.18, 1.36, -20.88),
					Vector3(-1.18, 1.36, -17.31),
					Vector3(-1.18, 2.84, -16.11),
					Vector3(1.18, 1.36, -20.88),
					Vector3(1.18, 1.36, -17.31),
					Vector3(1.18, 2.84, -16.11),
				],
				"triangles":[3, 4, 5, 1, 0, 2, 3, 5, 2, 3, 2, 0],
				"posts":[],
			}
		HYPERION:
			return {
				"vertices":[
					Vector3(-1.27, 0.41, 1.16),
					Vector3(-0.63, 1.45, 3.68),
					Vector3(-0.52, 1.18, 1.16),
					Vector3(0.0, -0.07, -2.01),
					Vector3(0.52, 1.18, 1.16),
					Vector3(0.63, 1.45, 3.68),
					Vector3(1.27, 0.41, 1.16),
				],
				"triangles":[5, 4, 6, 1, 0, 2, 6, 4, 3, 4, 2, 3, 2, 0, 3],
				"posts":[2, 3, 4, 3],
			}
		PONTOS:
			return {
				"vertices":[
					Vector3(3.03, 1.47, -4.47),
					Vector3(3.03, 1.47, -0.62),
					Vector3(3.61, 1.47, -5.62),
					Vector3(3.61, 2.2, -4.47),
					Vector3(3.61, 2.2, -0.62),
					Vector3(4.15, 1.47, -5.62),
					Vector3(4.15, 2.2, -4.47),
					Vector3(4.15, 2.2, -0.62),
					Vector3(4.72, 1.47, -4.47),
					Vector3(4.72, 1.47, -0.62),
				],
				"triangles":[0, 3, 4, 0, 4, 1, 8, 6, 5, 3, 2, 5, 3, 5, 6, 8, 9, 7, 8, 7, 6, 0, 2, 3, 6, 7, 3, 3, 7, 4],
				"posts":[0, 3, 6, 8, 2, 3, 5, 6, 3, 6],
			}
		LIR:
			return {
				"vertices":[
					Vector3(-0.77, 0.88, -9.92),
					Vector3(-0.56, 0.89, -6.35),
					Vector3(-0.55, 1.48, -9.06),
					Vector3(-0.39, 1.39, -6.51),
					Vector3(-0.03, 0.98, -10.81),
					Vector3(-0.03, 1.71, -6.71),
					Vector3(-0.03, 1.76, -9.17),
					Vector3(0.33, 1.39, -6.51),
					Vector3(0.49, 1.48, -9.06),
					Vector3(0.5, 0.89, -6.35),
					Vector3(0.71, 0.88, -9.92),
				],
				"triangles":[5, 6, 8, 5, 8, 7, 5, 3, 2, 5, 2, 6, 9, 7, 10, 10, 7, 8, 10, 8, 4, 4, 8, 6, 1, 0, 3, 3, 0, 2, 0, 4, 2, 2, 4, 6],
				"posts":[2, 6, 6, 8, 2, 0, 8, 10],
			}
		AQUARIUS:
			return {
				"vertices":[
					Vector3(-2.45, 1.16, -4.08),
					Vector3(-2.04, 0.48, -4.95),
					Vector3(-1.54, 1.78, -4.09),
					Vector3(0.0, 0.67, -5.91),
					Vector3(0.0, 2.2, -4.08),
					Vector3(1.54, 1.78, -4.09),
					Vector3(2.04, 0.48, -4.95),
					Vector3(2.45, 1.16, -4.08),
				],
				"triangles":[3, 6, 5, 3, 5, 4, 5, 6, 7, 2, 1, 3, 3, 4, 2, 2, 0, 1],
				"posts":[2, 3, 3, 5],
			}
	return {}
