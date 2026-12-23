class_name Loading
extends Control
## Mission briefing shown while the match is built and effects are warmed up.
## The background is a scene staged in this game (art/keyart.gd).

const TIPS := [
	"연사할수록 총구가 올라갑니다. 마우스를 살짝 아래로 당겨 보세요.",
	"멈춰서 앉으면 탄이 가장 곧게 나갑니다.",
	"점프샷은 기관단총과 권총이 유리합니다.",
	"Shift로 걸으면 발소리가 나지 않습니다.",
	"저격소총은 조준경 없이 쏘면 크게 빗나갑니다.",
	"적이 쏜 순간에만 레이더에 붉은 점으로 나타납니다.",
	"중앙이 막히면 창고 안쪽 길로 돌아가 보세요.",
	"나무상자와 팔레트는 모든 총알이 뚫습니다. 뒤에 숨은 적을 노려 보세요.",
	"창고 벽은 저격소총만 뚫을 수 있습니다.",
	"수류탄은 버튼을 누르고 있으면 던질 순간을 고를 수 있습니다.",
	"착지한 직후에는 느려집니다. 뛰어내린 뒤 바로 교전하지 마세요.",
]

const HORDE_TIPS := [
	"5웨이브와 10웨이브에는 파쇄자가 나옵니다. 몸짓을 보고 다음 공격을 읽으세요.",
	"파쇄자가 바닥을 내려치면 충격파가 퍼집니다. 가까이 왔을 때 점프하세요.",
	"돌진하는 파쇄자를 벽으로 유인하면 기절합니다. 그동안 피해가 두 배로 들어갑니다.",
	"쓰러진 동료 옆에서 E를 길게 누르면 그 자리에서 일으킬 수 있습니다.",
	"동료를 일으키는 동안에는 움직일 수 없습니다. 주변부터 정리하세요.",
	"머리를 맞히면 훨씬 적은 탄으로 쓰러뜨릴 수 있습니다.",
	"감염자가 팔을 들면 한 걸음 물러나세요. 헛손질을 합니다.",
	"처치할 때마다 주무기 예비 탄이 조금씩 채워집니다.",
	"웨이브를 넘기면 체력과 탄약이 가득 차고, 쓰러진 동료가 돌아옵니다.",
	"거구는 느리지만 아주 단단합니다. 뒤로 물러나며 함께 쏘세요.",
	"3웨이브부터 빠르게 달려오는 질주자가 섞여 나옵니다.",
	"동료 봇은 플레이어 곁을 지킵니다. 등 뒤가 막힌 곳을 고르세요.",
]

var game: Game
var solids: Array = []
var map := Settings.map
var mode := Settings.mode
var team_size := Settings.team_size
var progress := 0.0
var stage := ""
var _shown := 0.0
var _t := 0.0
var _tip := ""
var _out := -1.0
var _art: Texture2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tip = (TIPS.pick_random() as String).replace("창고", Arena.MAPS[map].hall)
	_art = load("res://assets/ui/%s%s.webp" % [Arena.MAPS[map].art, mode])
	if mode == "zombie":
		_tip = HORDE_TIPS.pick_random()


func finish() -> void:
	_out = 0.0


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	_shown = move_toward(_shown, progress, dt * 0.9)
	if _out >= 0.0:
		_out += dt / 0.4
		if _out >= 1.0:
			queue_free()
	queue_redraw()


func settled() -> bool:
	return _shown >= 0.999


func _draw() -> void:
	var slide := pow(maxf(_out, 0.0), 2.0) * size.x * 1.15
	draw_set_transform(Vector2(-slide, 0))
	draw_rect(Rect2(Vector2.ZERO, size), Kit.INK)
	# slow push-in on the key art
	var fit := maxf(size.x / _art.get_width(), size.y / _art.get_height()) * (1.10 - 0.07 * (1.0 - exp(-_t * 0.5)))
	var ext := _art.get_size() * fit
	draw_texture_rect(_art, Rect2(Vector2((size.x - ext.x) * 0.9, (size.y - ext.y) * 0.5), ext), false, Color(Color.WHITE.lerp(Color.BLACK, 1.0 - clampf(_t / 0.5, 0, 1)), 1.0))
	Kit.fade(self, Rect2(0, 0, size.x * 0.72, size.y), Color(Kit.INK, 0.97))
	_fade_up(Rect2(0, size.y - 260, size.x, 260), Color(Kit.INK, 0.96))
	_dust()
	if _out >= 0.0:
		draw_colored_polygon(PackedVector2Array([Vector2(size.x, 0), Vector2(size.x + 104, 0), Vector2(size.x + 14, size.y), Vector2(size.x, size.y)]), Kit.ACCENT)
	var bomb := mode == "bomb"
	var ease_in := 1.0 - pow(1.0 - clampf(_t / 0.5, 0, 1), 3)
	var x := 60.0 - (1.0 - ease_in) * 70.0
	Kit.hazard(self, Rect2(x, 46, 60, 8), Kit.ACCENT, 14)
	Kit.text(self, MatchState.MODES[mode].title, Vector2(x + 76, 57), 19, Kit.ACCENT, 0, 800)
	Kit.text(self, Arena.MAPS[map].title, Vector2(x - 5, 144), 90, Kit.PAPER, 0, 800)
	Kit.text(self, "동료와 함께 %d웨이브를 버티세요" % MatchState.WAVES if mode == "zombie" else "폭탄을 설치하거나 막아내세요. 5라운드 선취" if bomb else "먼저 %d킬을 올리는 팀이 승리합니다" % (team_size * 12), Vector2(x, 180), 19, Kit.PAPER, 0, 600)
	_rosters(bomb)
	var s := 3.7
	var o := Vector2(size.x - 60 - Arena.HALF.x * 2 * s, size.y - 142 - Arena.HALF.y * 2 * s + (1.0 - ease_in) * 60.0)
	draw_map(self, solids, o, s, Arena.MAPS[map].sites if bomb else {}, clampf(_t / 0.9, 0, 1))
	_footer()
	draw_set_transform(Vector2.ZERO)


func _fade_up(r: Rect2, col: Color) -> void:
	var none := Color(col, 0.0)
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([none, none, col, col]))


## Sunlit specks drifting over the picture.
func _dust() -> void:
	for i in 26:
		var a := i * 2.399
		var u := fposmod(i * 0.377 + _t * (0.010 + 0.004 * (i % 5)), 1.0)
		var v := fposmod(i * 0.618 - _t * (0.012 + 0.005 * (i % 3)), 1.0)
		var p := Vector2(lerpf(0.35, 1.0, u) * size.x + sin(_t * 0.6 + a) * 14.0, v * size.y)
		draw_circle(p, 1.0 + (i % 3) * 0.7, Color(1.0, 0.86, 0.62, 0.32 * sin(v * PI)))


func _rosters(bomb: bool) -> void:
	var n := team_size
	var row := minf(34.0, 270.0 / n)
	for t in 1 if mode == "zombie" else 2:
		var k := 1.0 - pow(1.0 - clampf((_t - 0.12 - t * 0.12) / 0.45, 0, 1), 3)
		var col: Color = SoldierModel.TEAM_COLORS[t]
		var w := 226.0
		var x := 60.0 + t * (w + 18.0) - (1.0 - k) * 60.0
		var y := 222.0
		Kit.text(self, "생존자" if mode == "zombie" else MatchState.TEAM_NAMES[t], Vector2(x, y + 20), 20, Color(col.lightened(0.35), k), 0, 800)
		if bomb:
			Kit.text(self, "공격" if t == 0 else "수비", Vector2(x + w, y + 20), 14, Color(Kit.PAPER, k), 2, 700)
		draw_rect(Rect2(x, y + 29, w * k, 3), col)
		if game == null:
			continue
		var i := 0
		for c in game.combatants:
			if c.team != t:
				continue
			var show := clampf((_t - 0.35 - i * 0.05) / 0.25, 0, 1)
			var me := c == game.human
			var r := Rect2(x, y + 40 + i * row, w, row - 4)
			Kit.fade(self, r, Color(Kit.ACCENT, 0.95 * show) if me else Color(1, 1, 1, 0.10 * show))
			Kit.text(self, c.display_name, Vector2(x + 12, r.get_center().y + 6), 16, Color(Kit.INK if me else Kit.PAPER, show), 0, 700, false)
			Kit.gun(self, c.primary, Vector2(x + w - 40, r.get_center().y), 60, Color(Kit.PAPER, 0.85 * show), row - 13)
			i += 1


func _footer() -> void:
	var y := size.y - 48.0
	var w := size.x - 120
	Kit.panel(self, Rect2(60, y - 48, 46, 24), Kit.ACCENT, 6)
	Kit.text(self, "TIP", Vector2(83, y - 30), 15, Kit.INK, 1, 800, false)
	Kit.text(self, _tip, Vector2(120, y - 29), 18, Kit.PAPER, 0, 600)
	var pct := Kit.text(self, "%d%%" % int(_shown * 100), Vector2(size.x - 60, y - 22), 38, Kit.ACCENT, 2, 800)
	Kit.text(self, stage, Vector2(size.x - 74 - pct, y - 28), 15, Kit.MUTED, 2, 600)
	draw_rect(Rect2(60, y, w, 8), Color(1, 1, 1, 0.14))
	draw_rect(Rect2(60, y, w * _shown, 8), Kit.ACCENT)
	# bright head and a glint running along the filled part
	var head := 60 + w * _shown
	draw_rect(Rect2(head - 3, y - 3, 4, 14), Kit.PAPER)
	var glint := 60 + fposmod(_t * 0.7, 1.0) * w
	if glint < head - 60:
		Kit.fade(self, Rect2(glint, y, 60, 8), Color(1, 1, 1, 0.55), false)


static func draw_map(ci: CanvasItem, list: Array, o: Vector2, s: float, sites: Dictionary, reveal := 1.0) -> void:
	var ext := Arena.HALF * 2 * s
	Kit.panel(ci, Rect2(o - Vector2(10, 10), ext + Vector2(20, 20)), Color("101b23"), 14)
	for i in 2:
		var w := 9.0 * s
		var zone := Rect2(o + Vector2(0 if i == 0 else ext.x - w, 0), Vector2(w, ext.y))
		ci.draw_rect(zone, Color(SoldierModel.TEAM_COLORS[i], 0.28))
	for b in list:
		var r: Rect2 = (b.rect as Rect2).intersection(Rect2(-Arena.HALF, Arena.HALF * 2))
		if r.position.x + Arena.HALF.x > reveal * Arena.HALF.x * 2:
			continue
		ci.draw_rect(Rect2(o + (r.position + Arena.HALF) * s, r.size * s), Color("7f95a3") if b.y1 > 1.5 else Color("43545f"))
	for id in sites:
		var p := o + (Vector2(sites[id].x, sites[id].z) + Arena.HALF) * s
		var h := 1.6 * s
		ci.draw_rect(Rect2(p - Vector2(h, h), Vector2(h, h) * 2), Kit.ACCENT)
		Kit.text(ci, id, p + Vector2(0, h * 0.62), int(h * 1.7), Kit.INK, 1, 800, false)
