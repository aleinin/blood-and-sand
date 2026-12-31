class_name Poses
extends RefCounted
## Key poses in degrees. +x raises a limb forward, +y turns left, +z lifts the right arm outward.
## The simulation reads attack poses too: Blade works out where the weapon really is from them.

const LEGS := {"th_l": Vector3(26, 0, -5), "kn_l": Vector3(-30, 0, 0), "th_r": Vector3(-12, 0, 7), "kn_r": Vector3(-26, 0, 0)}
const STANCES := {
	"sword": {"spine": Vector3(8, -18, 0), "neck": Vector3(-6, 16, 0), "sh_r": Vector3(10, -10, 22), "el_r": Vector3(80, 0, 0),
		"wr_r": Vector3(-42, 0, 0), "sh_l": Vector3(38, 0, -14), "el_l": Vector3(62, 0, 0), "shield": Vector3(0, 12, 0), "drop": 0.06},
	"dual": {"spine": Vector3(14, 12, 0), "neck": Vector3(-10, -10, 0), "sh_r": Vector3(-6, 0, 34), "el_r": Vector3(74, 0, 0),
		"wr_r": Vector3(-58, 14, 0), "sh_l": Vector3(44, 10, -20), "el_l": Vector3(66, 0, 0), "wr_l": Vector3(-50, 0, 0), "drop": 0.12},
	"trident": {"spine": Vector3(10, -34, 0), "neck": Vector3(-6, 30, 0), "sh_r": Vector3(-14, 0, 26), "el_r": Vector3(92, 0, 0),
		"wr_r": Vector3(-84, 0, 0), "sh_l": Vector3(34, 20, -22), "el_l": Vector3(34, 0, 0), "drop": 0.09},
	"nervous": {"spine": Vector3(16, -24, 0), "neck": Vector3(-14, 20, 0), "sh_r": Vector3(2, 0, 14), "el_r": Vector3(98, 0, 0),
		"wr_r": Vector3(-50, 0, 0), "sh_l": Vector3(58, 14, -6), "el_l": Vector3(58, 0, 0), "shield": Vector3(4, 4, 0), "drop": 0.1},
	"low": {"spine": Vector3(26, 20, 0), "neck": Vector3(-22, -16, 0), "sh_r": Vector3(-34, 0, 30), "el_r": Vector3(70, 0, 0),
		"wr_r": Vector3(-46, 0, 0), "sh_l": Vector3(40, 26, -20), "el_l": Vector3(50, 0, 0), "shield": Vector3(10, 30, 0), "drop": 0.2},
	"brute": {"spine": Vector3(4, -10, 0), "neck": Vector3(4, 8, 0), "sh_r": Vector3(-10, 0, 34), "el_r": Vector3(44, 0, 0),
		"wr_r": Vector3(-70, 0, 0), "sh_l": Vector3(20, 0, -30), "el_l": Vector3(70, 0, 0), "shield": Vector3(0, 24, 0), "drop": 0.04},
}
const BLOCKS := {
	"sword": {"spine": Vector3(14, -30, 0), "neck": Vector3(-8, 28, 0), "sh_r": Vector3(-14, -10, 26), "el_r": Vector3(95, 0, 0),
		"wr_r": Vector3(-72, 0, 0), "sh_l": Vector3(66, 24, 0), "el_l": Vector3(42, 0, 0), "shield": Vector3(4, 0, 0), "drop": 0.15},
	"dual": {"spine": Vector3(10, 0, 0), "neck": Vector3(-4, 0, 0), "sh_r": Vector3(62, 26, 0), "el_r": Vector3(62, 0, 0),
		"wr_r": Vector3(-16, 0, -34), "sh_l": Vector3(62, -26, 0), "el_l": Vector3(62, 0, 0), "wr_l": Vector3(-16, 0, 34), "drop": 0.14},
	"trident": {"spine": Vector3(8, -8, 0), "neck": Vector3(-4, 6, 0), "sh_r": Vector3(64, 10, 0), "el_r": Vector3(50, 0, 0),
		"wr_r": Vector3(-114, 74, 0), "sh_l": Vector3(64, -10, 0), "el_l": Vector3(50, 0, 0), "drop": 0.14},
}
const STAGGERS := [
	{"spine": Vector3(-24, 14, 8), "neck": Vector3(-18, 0, 0), "sh_r": Vector3(40, -50, 40), "el_r": Vector3(45, 0, 0),
		"wr_r": Vector3(-20, 0, 0), "sh_l": Vector3(30, 40, -45), "el_l": Vector3(40, 0, 0), "shield": Vector3(0, 60, 15), "drop": 0.08},
	{"spine": Vector3(30, -34, -10), "neck": Vector3(24, -20, 0), "sh_r": Vector3(-20, 0, 40), "el_r": Vector3(60, 0, 0),
		"wr_r": Vector3(-40, 0, 0), "sh_l": Vector3(70, 30, -10), "el_l": Vector3(90, 0, 0), "shield": Vector3(-20, 40, 0), "drop": 0.16},
	{"spine": Vector3(-10, 48, -12), "neck": Vector3(-8, 34, 0), "sh_r": Vector3(60, 10, 30), "el_r": Vector3(30, 0, 0),
		"wr_r": Vector3(-50, 0, 0), "sh_l": Vector3(-10, 30, -50), "el_l": Vector3(30, 0, 0), "shield": Vector3(0, 80, 20), "drop": 0.12},
]
const BROKEN := {
	"spine": Vector3(34, 0, 0), "neck": Vector3(20, 0, 0), "sh_r": Vector3(10, 0, 14), "el_r": Vector3(16, 0, 0),
	"wr_r": Vector3(-60, 0, 0), "sh_l": Vector3(12, 0, -14), "el_l": Vector3(16, 0, 0), "shield": Vector3(-30, 40, 0),
	"th_l": Vector3(82, 0, 0), "kn_l": Vector3(-88, 0, 0), "th_r": Vector3(4, 0, 0), "kn_r": Vector3(-88, 0, 0), "drop": 0.42,
}
const SNARED := {
	"spine": Vector3(30, 16, 8), "neck": Vector3(16, 20, 0), "sh_r": Vector3(40, 30, 6), "el_r": Vector3(96, 0, 0),
	"wr_r": Vector3(-20, 0, 0), "sh_l": Vector3(46, -30, -6), "el_l": Vector3(100, 0, 0), "shield": Vector3(10, 30, 0), "drop": 0.2,
}
const IMPALED := {
	"spine": Vector3(-34, 0, 10), "neck": Vector3(-38, 14, 0), "sh_r": Vector3(-30, 0, 62), "el_r": Vector3(24, 0, 0),
	"wr_r": Vector3(-70, 0, 0), "sh_l": Vector3(-24, 0, -66), "el_l": Vector3(30, 0, 0), "shield": Vector3(30, 60, 0),
	"th_l": Vector3(34, 0, -10), "kn_l": Vector3(-50, 0, 0), "th_r": Vector3(12, 0, 12), "kn_r": Vector3(-66, 0, 0),
}
const TUCK := {
	"spine": Vector3(58, 0, 0), "neck": Vector3(34, 0, 0), "sh_r": Vector3(52, 0, 24), "el_r": Vector3(70, 0, 0),
	"wr_r": Vector3(-70, 0, 0), "sh_l": Vector3(70, 0, -10), "el_l": Vector3(70, 0, 0), "shield": Vector3(20, 0, 0),
	"th_l": Vector3(104, 0, -4), "kn_l": Vector3(-118, 0, 0), "th_r": Vector3(88, 0, 4), "kn_r": Vector3(-112, 0, 0),
}
const ARCH := {
	"spine": Vector3(-34, 0, 0), "neck": Vector3(-34, 0, 0), "sh_r": Vector3(150, 0, 34), "el_r": Vector3(10, 0, 0),
	"wr_r": Vector3(-86, 0, 0), "sh_l": Vector3(130, 0, -40), "el_l": Vector3(14, 0, 0), "shield": Vector3(-40, 0, 0),
	"th_l": Vector3(38, 0, -6), "kn_l": Vector3(-64, 0, 0), "th_r": Vector3(-10, 0, 6), "kn_r": Vector3(-40, 0, 0),
}
const WHIRL := {
	"spine": Vector3(30, -30, 0), "neck": Vector3(-20, 24, 0), "sh_r": Vector3(70, -70, 10), "el_r": Vector3(8, 0, 0),
	"wr_r": Vector3(-88, 0, 0), "sh_l": Vector3(60, 60, -20), "el_l": Vector3(20, 0, 0), "shield": Vector3(0, 60, 0),
	"th_l": Vector3(84, 0, -14), "kn_l": Vector3(-96, 0, 0), "th_r": Vector3(-26, 0, 26), "kn_r": Vector3(-22, 0, 0), "drop": 0.36,
}
const VICTORY := {
	"spine": Vector3(-8, 0, 0), "neck": Vector3(-14, 0, 0), "sh_r": Vector3(168, 0, 12), "el_r": Vector3(8, 0, 0),
	"wr_r": Vector3(-88, 0, 0), "sh_l": Vector3(20, 0, -30), "el_l": Vector3(40, 0, 0), "shield": Vector3(0, 40, 0),
}
## Attack animations: overrides on the stance for [windup, end of swing].
const ATTACKS := {
	"slash_rl": [
		{"spine": Vector3(6, -52, 0), "neck": Vector3(-4, 46, 0), "sh_r": Vector3(88, -72, 0), "el_r": Vector3(55, 0, 0), "wr_r": Vector3(-50, 0, 0), "drop": 0.1},
		{"spine": Vector3(16, 42, 0), "neck": Vector3(-8, -32, 0), "sh_r": Vector3(72, 62, 0), "el_r": Vector3(12, 0, 0), "wr_r": Vector3(-84, 0, 0), "drop": 0.14}],
	"slash_rl_low": [
		{"spine": Vector3(24, -58, 0), "neck": Vector3(-16, 50, 0), "sh_r": Vector3(34, -70, 0), "el_r": Vector3(36, 0, 0), "wr_r": Vector3(-62, 0, 0), "drop": 0.24},
		{"spine": Vector3(-2, 46, 0), "neck": Vector3(0, -36, 0), "sh_r": Vector3(98, 58, 0), "el_r": Vector3(12, 0, 0), "wr_r": Vector3(-88, 0, 0), "drop": 0.06}],
	"slash_rl_high": [
		{"spine": Vector3(-10, -46, 6), "neck": Vector3(6, 40, 0), "sh_r": Vector3(140, -48, 0), "el_r": Vector3(66, 0, 0), "wr_r": Vector3(-30, 0, 0), "drop": 0.03},
		{"spine": Vector3(30, 44, 0), "neck": Vector3(-20, -34, 0), "sh_r": Vector3(48, 56, 0), "el_r": Vector3(10, 0, 0), "wr_r": Vector3(-80, 0, 0), "drop": 0.2}],
	"slash_lr": [
		{"spine": Vector3(8, 46, 0), "neck": Vector3(-4, -40, 0), "sh_r": Vector3(86, 74, 0), "el_r": Vector3(72, 0, 0), "wr_r": Vector3(-55, 0, 0), "drop": 0.12},
		{"spine": Vector3(14, -44, 0), "neck": Vector3(-6, 36, 0), "sh_r": Vector3(78, -66, 0), "el_r": Vector3(8, 0, 0), "wr_r": Vector3(-86, 0, 0), "drop": 0.12}],
	"slash_lr_low": [
		{"spine": Vector3(26, 52, 0), "neck": Vector3(-18, -44, 0), "sh_r": Vector3(44, 72, 0), "el_r": Vector3(56, 0, 0), "wr_r": Vector3(-70, 0, 0), "drop": 0.26},
		{"spine": Vector3(-4, -46, 0), "neck": Vector3(2, 38, 0), "sh_r": Vector3(104, -60, 0), "el_r": Vector3(8, 0, 0), "wr_r": Vector3(-88, 0, 0), "drop": 0.05}],
	"slash_lr_high": [
		{"spine": Vector3(-8, 50, -6), "neck": Vector3(4, -42, 0), "sh_r": Vector3(112, 66, 0), "el_r": Vector3(74, 0, 0), "wr_r": Vector3(-66, 0, 0), "drop": 0.08},
		{"spine": Vector3(28, -42, 0), "neck": Vector3(-18, 34, 0), "sh_r": Vector3(52, -62, 0), "el_r": Vector3(8, 0, 0), "wr_r": Vector3(-82, 0, 0), "drop": 0.2}],
	"thrust": [
		{"spine": Vector3(10, -48, 0), "neck": Vector3(-6, 44, 0), "sh_r": Vector3(-42, 0, 14), "el_r": Vector3(112, 0, 0), "wr_r": Vector3(-74, 0, 0), "drop": 0.16},
		{"spine": Vector3(26, 34, 0), "neck": Vector3(-20, -28, 0), "sh_r": Vector3(68, -30, 0), "el_r": Vector3(4, 0, 0), "wr_r": Vector3(-92, 0, 0), "drop": 0.24}],
	"thrust_high": [
		{"spine": Vector3(-4, -50, 0), "neck": Vector3(2, 46, 0), "sh_r": Vector3(104, -40, 30), "el_r": Vector3(108, 0, 0), "wr_r": Vector3(-200, 0, 0), "drop": 0.06},
		{"spine": Vector3(24, 36, 0), "neck": Vector3(-18, -30, 0), "sh_r": Vector3(90, -32, 0), "el_r": Vector3(6, 0, 0), "wr_r": Vector3(-128, 0, 0), "drop": 0.14}],
	"thrust_low": [
		{"spine": Vector3(30, -44, 0), "neck": Vector3(-24, 40, 0), "sh_r": Vector3(-60, 0, 10), "el_r": Vector3(96, 0, 0), "wr_r": Vector3(-60, 0, 0), "drop": 0.32},
		{"spine": Vector3(30, 30, 0), "neck": Vector3(-26, -24, 0), "sh_r": Vector3(48, -26, 0), "el_r": Vector3(6, 0, 0), "wr_r": Vector3(-70, 0, 0), "drop": 0.34}],
	"overhead": [
		{"spine": Vector3(-16, -14, 0), "neck": Vector3(8, 12, 0), "sh_r": Vector3(168, 0, 8), "el_r": Vector3(64, 0, 0), "wr_r": Vector3(-20, 0, 0), "drop": 0.02},
		{"spine": Vector3(42, 12, 0), "neck": Vector3(-26, -8, 0), "sh_r": Vector3(42, 10, 0), "el_r": Vector3(10, 0, 0), "wr_r": Vector3(-88, 0, 0), "drop": 0.22}],
	"overhead_twist": [
		{"spine": Vector3(-20, -48, 10), "neck": Vector3(10, 42, 0), "sh_r": Vector3(176, -20, 14), "el_r": Vector3(86, 0, 0), "wr_r": Vector3(-24, 0, 0), "drop": 0.1},
		{"spine": Vector3(46, 20, 0), "neck": Vector3(-30, -14, 0), "sh_r": Vector3(40, 4, 0), "el_r": Vector3(8, 0, 0), "wr_r": Vector3(-88, 0, 0), "drop": 0.26}],
	"bash": [
		{"spine": Vector3(10, 40, 0), "neck": Vector3(-6, -34, 0), "sh_l": Vector3(8, 0, -16), "el_l": Vector3(104, 0, 0), "drop": 0.14},
		{"spine": Vector3(20, -46, 0), "neck": Vector3(-10, 40, 0), "sh_l": Vector3(82, 26, 0), "el_l": Vector3(8, 0, 0), "shield": Vector3(-8, 0, 0), "drop": 0.12}],
	"bash_up": [
		{"spine": Vector3(30, 34, 0), "neck": Vector3(-20, -28, 0), "sh_l": Vector3(-6, 0, -20), "el_l": Vector3(84, 0, 0), "shield": Vector3(20, 0, 0), "drop": 0.3},
		{"spine": Vector3(4, -44, 0), "neck": Vector3(-4, 38, 0), "sh_l": Vector3(100, 24, 0), "el_l": Vector3(12, 0, 0), "shield": Vector3(-26, 0, 0), "drop": 0.04}],
	"kick": [
		{"spine": Vector3(-8, -10, 0), "th_r": Vector3(96, 0, 0), "kn_r": Vector3(-124, 0, 0), "drop": 0.05},
		{"spine": Vector3(-34, 10, 0), "neck": Vector3(24, 0, 0), "sh_r": Vector3(-20, 0, 60), "sh_l": Vector3(10, 0, -50), "th_r": Vector3(98, 0, 0), "kn_r": Vector3(-2, 0, 0), "drop": 0.05}],
	"charge": [
		{"spine": Vector3(30, -34, 0), "neck": Vector3(-22, 30, 0), "sh_l": Vector3(58, 22, 0), "el_l": Vector3(60, 0, 0), "drop": 0.28},
		{"spine": Vector3(40, -40, 0), "neck": Vector3(-30, 36, 0), "sh_l": Vector3(74, 24, 0), "el_l": Vector3(34, 0, 0), "drop": 0.14}],
	"spin": [
		{"spine": Vector3(12, -64, 0), "neck": Vector3(-8, 50, 0), "sh_r": Vector3(84, -80, 0), "el_r": Vector3(14, 0, 0), "wr_r": Vector3(-84, 0, 0), "drop": 0.24},
		{"spine": Vector3(12, -20, 0), "sh_r": Vector3(86, -60, 0), "el_r": Vector3(4, 0, 0), "wr_r": Vector3(-88, 0, 0), "drop": 0.18}],
	"slam": [
		{"spine": Vector3(-26, 0, 0), "neck": Vector3(14, 0, 0), "sh_r": Vector3(172, 0, 14), "el_r": Vector3(40, 0, 0), "wr_r": Vector3(-20, 0, 0), "sh_l": Vector3(168, 0, -14), "el_l": Vector3(30, 0, 0), "drop": -0.1},
		{"spine": Vector3(58, 0, 0), "neck": Vector3(-34, 0, 0), "sh_r": Vector3(30, 0, 6), "el_r": Vector3(8, 0, 0), "wr_r": Vector3(-88, 0, 0), "sh_l": Vector3(34, 0, -6), "el_l": Vector3(8, 0, 0), "shield": Vector3(40, 0, 0), "drop": 0.42}],
	"hurl": [
		{"spine": Vector3(-14, -8, 0), "neck": Vector3(-12, 6, 0), "sh_r": Vector3(118, -4, 6), "el_r": Vector3(34, 0, 0), "wr_r": Vector3(-88, 0, 0), "sh_l": Vector3(104, 20, 0), "el_l": Vector3(40, 0, 0), "drop": 0.12},
		{"spine": Vector3(48, 6, 0), "neck": Vector3(-28, -4, 0), "sh_r": Vector3(40, 0, 0), "el_r": Vector3(10, 0, 0), "wr_r": Vector3(-96, 0, 0), "sh_l": Vector3(44, 10, 0), "el_l": Vector3(30, 0, 0), "drop": 0.3}],
	"cross": [
		{"spine": Vector3(-8, 0, 0), "neck": Vector3(4, 0, 0), "sh_r": Vector3(112, -72, 0), "el_r": Vector3(50, 0, 0), "wr_r": Vector3(-44, 0, 0),
			"sh_l": Vector3(112, 72, 0), "el_l": Vector3(50, 0, 0), "wr_l": Vector3(-44, 0, 0), "drop": 0.04},
		{"spine": Vector3(30, 0, 0), "neck": Vector3(-22, 0, 0), "sh_r": Vector3(56, 52, 0), "el_r": Vector3(8, 0, 0), "wr_r": Vector3(-84, 0, 0),
			"sh_l": Vector3(56, -52, 0), "el_l": Vector3(8, 0, 0), "wr_l": Vector3(-84, 0, 0), "drop": 0.22}],
	"cross_open": [
		{"spine": Vector3(26, 0, 0), "neck": Vector3(-18, 0, 0), "sh_r": Vector3(64, 60, 0), "el_r": Vector3(70, 0, 0), "wr_r": Vector3(-70, 0, 0),
			"sh_l": Vector3(64, -60, 0), "el_l": Vector3(70, 0, 0), "wr_l": Vector3(-70, 0, 0), "drop": 0.24},
		{"spine": Vector3(6, 0, 0), "neck": Vector3(-4, 0, 0), "sh_r": Vector3(86, -62, 0), "el_r": Vector3(6, 0, 0), "wr_r": Vector3(-88, 0, 0),
			"sh_l": Vector3(86, 62, 0), "el_l": Vector3(6, 0, 0), "wr_l": Vector3(-88, 0, 0), "drop": 0.08}],
	"whirl": [
		{"spine": Vector3(14, -50, 0), "neck": Vector3(-10, 40, 0), "sh_r": Vector3(80, -70, 0), "el_r": Vector3(16, 0, 0), "wr_r": Vector3(-88, 0, 0),
			"sh_l": Vector3(76, 70, 0), "el_l": Vector3(16, 0, 0), "wr_l": Vector3(-88, 0, 0), "drop": 0.2},
		{"spine": Vector3(10, 0, 0), "sh_r": Vector3(84, -78, 0), "el_r": Vector3(6, 0, 0), "wr_r": Vector3(-88, 0, 0),
			"sh_l": Vector3(84, 78, 0), "el_l": Vector3(6, 0, 0), "wr_l": Vector3(-88, 0, 0), "drop": 0.14}],
	"fang": [
		{"spine": Vector3(20, 0, 0), "neck": Vector3(-14, 0, 0), "sh_r": Vector3(-46, 0, 16), "el_r": Vector3(108, 0, 0), "wr_r": Vector3(-80, 0, 0),
			"sh_l": Vector3(-46, 0, -16), "el_l": Vector3(108, 0, 0), "wr_l": Vector3(-80, 0, 0), "drop": 0.3},
		{"spine": Vector3(34, 0, 0), "neck": Vector3(-28, 0, 0), "sh_r": Vector3(60, 12, 0), "el_r": Vector3(4, 0, 0), "wr_r": Vector3(-94, 0, 0),
			"sh_l": Vector3(60, -12, 0), "el_l": Vector3(4, 0, 0), "wr_l": Vector3(-94, 0, 0), "drop": 0.16}],
	"plunge": [
		{"spine": Vector3(-6, 0, 0), "neck": Vector3(16, 0, 0), "sh_r": Vector3(150, 0, 12), "el_r": Vector3(70, 0, 0), "wr_r": Vector3(-262, 0, 0),
			"sh_l": Vector3(150, 0, -12), "el_l": Vector3(70, 0, 0), "wr_l": Vector3(-262, 0, 0), "drop": 0.22},
		{"spine": Vector3(52, 0, 0), "neck": Vector3(-14, 0, 0), "sh_r": Vector3(56, 0, 4), "el_r": Vector3(16, 0, 0), "wr_r": Vector3(-150, 0, 0),
			"sh_l": Vector3(56, 0, -4), "el_l": Vector3(16, 0, 0), "wr_l": Vector3(-150, 0, 0), "drop": 0.42}],
	"net_throw": [
		{"spine": Vector3(-6, 54, 0), "neck": Vector3(0, -46, 0), "sh_l": Vector3(120, 60, -30), "el_l": Vector3(70, 0, 0), "drop": 0.12},
		{"spine": Vector3(26, -44, 0), "neck": Vector3(-18, 38, 0), "sh_l": Vector3(84, 6, 0), "el_l": Vector3(4, 0, 0), "drop": 0.16}],
}
const SPINS := ["spin", "whirl"]
## Short idle actions: [seconds, pose overrides] steps, played now and then while standing.
const IDLES := {
	"roll_shoulders": [[0.4, {"sh_r": Vector3(-10, 0, 40), "sh_l": Vector3(20, 0, -34), "neck": Vector3(-14, 0, 14)}], [0.45, {"neck": Vector3(6, 0, -16)}]],
	"look_around": [[0.6, {"neck": Vector3(-4, 62, 0), "spine": Vector3(6, 4, 0)}], [0.7, {"neck": Vector3(-4, -40, 0), "spine": Vector3(6, -26, 0)}]],
	"beat_shield": [[0.22, {"sh_r": Vector3(50, 40, 10), "el_r": Vector3(80, 0, 0), "wr_r": Vector3(-20, 0, 0)}], [0.12, {"sh_r": Vector3(66, 66, 0), "el_r": Vector3(64, 0, 0), "wr_r": Vector3(-20, 0, 0)}],
		[0.2, {"sh_r": Vector3(50, 40, 10), "el_r": Vector3(80, 0, 0), "wr_r": Vector3(-20, 0, 0)}], [0.12, {"sh_r": Vector3(66, 66, 0), "el_r": Vector3(64, 0, 0), "wr_r": Vector3(-20, 0, 0)}]],
	"flourish": [[0.2, {"wr_r": Vector3(60, 0, 0), "el_r": Vector3(70, 0, 0)}], [0.2, {"wr_r": Vector3(190, 0, 0), "el_r": Vector3(84, 0, 0)}], [0.18, {"wr_r": Vector3(318, 0, 0), "el_r": Vector3(80, 0, 0)}]],
	"twirl": [[0.2, {"wr_r": Vector3(80, 0, 0), "wr_l": Vector3(80, 0, 0)}], [0.2, {"wr_r": Vector3(200, 0, 0), "wr_l": Vector3(200, 0, 0)}], [0.18, {"wr_r": Vector3(302, 14, 0), "wr_l": Vector3(310, 0, 0)}]],
	"scrape": [[0.35, {"sh_r": Vector3(56, 34, 0), "el_r": Vector3(70, 0, 0), "wr_r": Vector3(-40, 0, -30), "sh_l": Vector3(56, -34, 0), "el_l": Vector3(70, 0, 0), "wr_l": Vector3(-40, 0, 30)}],
		[0.3, {"sh_r": Vector3(70, -30, 10), "el_r": Vector3(40, 0, 0), "wr_r": Vector3(-60, 0, 0), "sh_l": Vector3(70, 30, -10), "el_l": Vector3(40, 0, 0), "wr_l": Vector3(-60, 0, 0)}]],
	"plant_shaft": [[0.4, {"sh_r": Vector3(40, -30, 30), "el_r": Vector3(56, 0, 0), "wr_r": Vector3(4, 0, 0), "spine": Vector3(-2, -10, 0)}], [0.9, {"sh_r": Vector3(36, -30, 30), "el_r": Vector3(56, 0, 0), "wr_r": Vector3(4, 0, 0), "spine": Vector3(-4, -6, 0), "neck": Vector3(-10, 0, 0)}]],
	"swing_net": [[0.25, {"sh_l": Vector3(80, 30, -40), "el_l": Vector3(20, 0, 0)}], [0.25, {"sh_l": Vector3(-20, 0, -40), "el_l": Vector3(20, 0, 0)}], [0.25, {"sh_l": Vector3(80, 30, -40), "el_l": Vector3(20, 0, 0)}]],
	"wipe_brow": [[0.35, {"sh_r": Vector3(110, 40, 0), "el_r": Vector3(110, 0, 0), "neck": Vector3(10, 0, 0)}], [0.35, {"sh_r": Vector3(112, 10, 0), "el_r": Vector3(116, 0, 0), "neck": Vector3(4, 0, 0)}]],
	"bounce": [[0.14, {"drop": 0.06}], [0.14, {"drop": 0.24}], [0.14, {"drop": 0.06}], [0.14, {"drop": 0.24}]],
	"beckon": [[0.25, {"sh_l": Vector3(80, 10, -10), "el_l": Vector3(20, 0, 0), "shield": Vector3(0, 70, 0)}], [0.18, {"sh_l": Vector3(70, 10, -10), "el_l": Vector3(90, 0, 0), "shield": Vector3(0, 70, 0)}], [0.18, {"sh_l": Vector3(80, 10, -10), "el_l": Vector3(20, 0, 0), "shield": Vector3(0, 70, 0)}]],
	"pound_chest": [[0.2, {"sh_r": Vector3(50, 50, 30), "el_r": Vector3(110, 0, 0), "spine": Vector3(-14, 0, 0)}], [0.14, {"sh_r": Vector3(40, 66, 10), "el_r": Vector3(124, 0, 0), "spine": Vector3(-10, 0, 0)}],
		[0.2, {"sh_r": Vector3(50, 50, 30), "el_r": Vector3(110, 0, 0), "spine": Vector3(-14, 0, 0)}], [0.14, {"sh_r": Vector3(40, 66, 10), "el_r": Vector3(124, 0, 0), "spine": Vector3(-10, 0, 0)}]],
	"roar": [[0.8, {"spine": Vector3(-20, 0, 0), "neck": Vector3(-30, 0, 0), "sh_r": Vector3(20, 0, 70), "el_r": Vector3(40, 0, 0), "sh_l": Vector3(20, 0, -70), "el_l": Vector3(40, 0, 0), "shield": Vector3(0, 60, 0), "drop": 0.12}]],
}
const IDLES_FOR := {
	"sword": ["roll_shoulders", "beat_shield", "flourish", "look_around"],
	"dual": ["twirl", "scrape", "roll_shoulders", "bounce"],
	"trident": ["plant_shaft", "swing_net", "look_around", "roll_shoulders"],
	"nervous": ["wipe_brow", "look_around", "bounce", "roll_shoulders"],
	"low": ["bounce", "flourish", "beckon"],
	"brute": ["pound_chest", "roar", "roll_shoulders"],
}


static func stance(id: String) -> Dictionary:
	var out: Dictionary = LEGS.duplicate()
	out.merge(STANCES[id])
	return out


static func block(id: String) -> Dictionary:
	var out: Dictionary = LEGS.duplicate()
	out.merge(BLOCKS.get(id, BLOCKS.sword))
	return out


static func over(base: Dictionary, changes: Dictionary) -> Dictionary:
	var out := base.duplicate()
	out.merge(changes, true)
	return out


## A name ending in "~" is the left-handed mirror of that animation.
static func attack(anim: String, stage: int, stance_id: String) -> Dictionary:
	var changes: Dictionary = ATTACKS[anim.trim_suffix("~")][stage]
	return over(stance(stance_id), mirror(changes) if anim.ends_with("~") else changes)


static func mirror(pose: Dictionary) -> Dictionary:
	var out := {}
	for key: String in pose:
		var to := key
		if key.ends_with("_r"): to = key.trim_suffix("_r") + "_l"
		elif key.ends_with("_l"): to = key.trim_suffix("_l") + "_r"
		out[to] = pose[key] * Vector3(1, -1, -1) if pose[key] is Vector3 else pose[key]
	return out


## The exact pose at progress p of the active swing.
static func swing(anim: String, p: float, stance_id: String) -> Dictionary:
	var from := attack(anim, 0, stance_id)
	var to := attack(anim, 1, stance_id)
	var t := 1.0 - pow(1.0 - p, 2.0)
	var out := mix(from, to, t)
	if anim.begins_with("slash") or anim.begins_with("cross"):   # the arm whips out straight early, so the edge leads across the front
		var whip := smoothstep(0.0, 0.4, t)
		for id: String in ["el_r", "wr_r", "el_l", "wr_l"]:
			if from.has(id): out[id] = (from[id] as Vector3).lerp(to.get(id, Vector3.ZERO), whip)
		for id: String in ["sh_r", "sh_l"]: out[id].x = lerpf(from[id].x, to[id].x, smoothstep(0.0, 0.7, t))
	return out


static func mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key: String in a:
		if a[key] is Vector3: out[key] = (a[key] as Vector3).lerp(b.get(key, Vector3.ZERO), t)
		else: out[key] = lerpf(a[key], b.get(key, 0.0), t)
	for key: String in b:
		if not out.has(key): out[key] = b[key] * t
	return out
