class_name Poses
extends RefCounted
## Key poses in degrees. +x raises a limb forward, +y turns left.

const GUARD := {
	"spine": Vector3(8, -18, 0), "neck": Vector3(-6, 16, 0), "sh_r": Vector3(10, -10, 22), "el_r": Vector3(80, 0, 0),
	"wr_r": Vector3(-42, 0, 0), "sh_l": Vector3(38, 0, -14), "el_l": Vector3(62, 0, 0), "shield": Vector3(0, 12, 0),
	"th_l": Vector3(26, 0, -5), "kn_l": Vector3(-30, 0, 0), "th_r": Vector3(-12, 0, 7), "kn_r": Vector3(-26, 0, 0), "drop": 0.06,
}
const BLOCK := {
	"spine": Vector3(14, -30, 0), "neck": Vector3(-8, 28, 0), "sh_r": Vector3(-14, -10, 26), "el_r": Vector3(95, 0, 0),
	"wr_r": Vector3(-72, 0, 0), "sh_l": Vector3(66, 24, 0), "el_l": Vector3(42, 0, 0), "shield": Vector3(4, 0, 0),
	"th_l": Vector3(42, 0, -5), "kn_l": Vector3(-52, 0, 0), "th_r": Vector3(-14, 0, 8), "kn_r": Vector3(-42, 0, 0), "drop": 0.15,
}
const STAGGER := {
	"spine": Vector3(-24, 14, 8), "neck": Vector3(-18, 0, 0), "sh_r": Vector3(40, -50, 40), "el_r": Vector3(45, 0, 0),
	"wr_r": Vector3(-20, 0, 0), "sh_l": Vector3(30, 40, -45), "el_l": Vector3(40, 0, 0), "shield": Vector3(0, 60, 15),
	"th_l": Vector3(34, 0, 0), "kn_l": Vector3(-20, 0, 0), "th_r": Vector3(-24, 0, 6), "kn_r": Vector3(-30, 0, 0), "drop": 0.08,
}
const BROKEN := {
	"spine": Vector3(34, 0, 0), "neck": Vector3(20, 0, 0), "sh_r": Vector3(10, 0, 14), "el_r": Vector3(16, 0, 0),
	"wr_r": Vector3(-60, 0, 0), "sh_l": Vector3(12, 0, -14), "el_l": Vector3(16, 0, 0), "shield": Vector3(-30, 40, 0),
	"th_l": Vector3(82, 0, 0), "kn_l": Vector3(-88, 0, 0), "th_r": Vector3(4, 0, 0), "kn_r": Vector3(-88, 0, 0), "drop": 0.42,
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
	"th_l": Vector3(6, 0, -8), "kn_l": Vector3(-6, 0, 0), "th_r": Vector3(-6, 0, 8), "kn_r": Vector3(-6, 0, 0),
}
## Each attack animation: overrides on GUARD for [windup, end of swing].
const ATTACKS := {
	"slash_rl": [
		{"spine": Vector3(6, -52, 0), "neck": Vector3(-4, 46, 0), "sh_r": Vector3(88, -72, 0), "el_r": Vector3(55, 0, 0), "wr_r": Vector3(-50, 0, 0), "drop": 0.1},
		{"spine": Vector3(16, 42, 0), "neck": Vector3(-8, -32, 0), "sh_r": Vector3(72, 62, 0), "el_r": Vector3(12, 0, 0), "wr_r": Vector3(-84, 0, 0), "drop": 0.14}],
	"slash_lr": [
		{"spine": Vector3(8, 46, 0), "neck": Vector3(-4, -40, 0), "sh_r": Vector3(86, 74, 0), "el_r": Vector3(72, 0, 0), "wr_r": Vector3(-55, 0, 0), "drop": 0.12},
		{"spine": Vector3(14, -44, 0), "neck": Vector3(-6, 36, 0), "sh_r": Vector3(78, -66, 0), "el_r": Vector3(8, 0, 0), "wr_r": Vector3(-86, 0, 0), "drop": 0.12}],
	"thrust": [
		{"spine": Vector3(10, -48, 0), "neck": Vector3(-6, 44, 0), "sh_r": Vector3(-42, 0, 14), "el_r": Vector3(112, 0, 0), "wr_r": Vector3(-74, 0, 0), "drop": 0.16},
		{"spine": Vector3(26, 34, 0), "neck": Vector3(-20, -28, 0), "sh_r": Vector3(68, -20, 0), "el_r": Vector3(4, 0, 0), "wr_r": Vector3(-90, 0, 0), "drop": 0.2,
			"th_l": Vector3(58, 0, -4), "kn_l": Vector3(-56, 0, 0), "th_r": Vector3(-34, 0, 6), "kn_r": Vector3(-12, 0, 0)}],
	"overhead": [
		{"spine": Vector3(-16, -14, 0), "neck": Vector3(8, 12, 0), "sh_r": Vector3(168, 0, 8), "el_r": Vector3(64, 0, 0), "wr_r": Vector3(-20, 0, 0), "drop": 0.02},
		{"spine": Vector3(42, 12, 0), "neck": Vector3(-26, -8, 0), "sh_r": Vector3(42, 10, 0), "el_r": Vector3(10, 0, 0), "wr_r": Vector3(-88, 0, 0), "drop": 0.22,
			"th_l": Vector3(56, 0, -4), "kn_l": Vector3(-62, 0, 0), "th_r": Vector3(-26, 0, 6), "kn_r": Vector3(-30, 0, 0)}],
	"bash": [
		{"spine": Vector3(10, 40, 0), "neck": Vector3(-6, -34, 0), "sh_l": Vector3(8, 0, -16), "el_l": Vector3(104, 0, 0), "drop": 0.14},
		{"spine": Vector3(20, -46, 0), "neck": Vector3(-10, 40, 0), "sh_l": Vector3(82, 26, 0), "el_l": Vector3(8, 0, 0), "shield": Vector3(-8, 0, 0), "drop": 0.12}],
	"kick": [
		{"spine": Vector3(-6, 0, 0), "th_r": Vector3(74, 0, 0), "kn_r": Vector3(-110, 0, 0), "th_l": Vector3(4, 0, 0), "kn_l": Vector3(-14, 0, 0), "drop": 0.03},
		{"spine": Vector3(-26, 0, 0), "th_r": Vector3(92, 0, 0), "kn_r": Vector3(-4, 0, 0), "th_l": Vector3(-6, 0, 0), "kn_l": Vector3(-10, 0, 0), "drop": 0.02}],
	"charge": [
		{"spine": Vector3(30, -34, 0), "neck": Vector3(-22, 30, 0), "sh_l": Vector3(58, 22, 0), "el_l": Vector3(60, 0, 0), "drop": 0.28,
			"th_l": Vector3(62, 0, 0), "kn_l": Vector3(-84, 0, 0), "th_r": Vector3(-20, 0, 0), "kn_r": Vector3(-62, 0, 0)},
		{"spine": Vector3(40, -40, 0), "neck": Vector3(-30, 36, 0), "sh_l": Vector3(74, 24, 0), "el_l": Vector3(34, 0, 0), "drop": 0.14, "run": true}],
	"spin": [
		{"spine": Vector3(12, -64, 0), "neck": Vector3(-8, 50, 0), "sh_r": Vector3(84, -80, 0), "el_r": Vector3(14, 0, 0), "wr_r": Vector3(-84, 0, 0), "drop": 0.24},
		{"spine": Vector3(12, -20, 0), "sh_r": Vector3(86, -60, 0), "el_r": Vector3(4, 0, 0), "wr_r": Vector3(-88, 0, 0), "drop": 0.18}],
}


static func attack(anim: String, stage: int) -> Dictionary:
	var out: Dictionary = GUARD.duplicate()
	out.merge(ATTACKS[anim][stage], true)
	return out


static func mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key: String in a:
		if a[key] is Vector3: out[key] = (a[key] as Vector3).lerp(b.get(key, Vector3.ZERO), t)
		elif a[key] is float: out[key] = lerpf(a[key], b.get(key, 0.0), t)
	for key: String in b:
		if not out.has(key): out[key] = b[key] * t if not b[key] is bool else b[key]
	return out
