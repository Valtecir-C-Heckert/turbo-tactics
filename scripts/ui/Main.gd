extends Control

## Controlador principal do Turbo Tactics (Godot 4.3+).
## Layout Fullscreen Estilo TFT (arena 3D ocupa 100% da tela, HUD flutuante unificada):
##  - Topo central: Pílula compacta (Volta • HP • Sequência • ▶ LARGADA / ⚡1x-2x)
##  - Topo direito: 2 botões discretos (🔊 Som e ↻ Reiniciar)
##  - Esquerda: Pílulas flutuantes compactas de Sinergias (sem caixa gigante opaca)
##  - Direita: Livre na preparação (card flutuante só ao clicar num carro, com ✕); Medidor de Dano no combate
##  - Rodapé central: Dock Unificado TFT (Ouro + Nível/XP + Reroll + Probabilidades + 5 Cartas 3D)

var engine: GameEngine
var arena: TrackArena3D
var audio: AudioManager

# Referências de HUD
var lbl_round: Label
var lbl_hp: Label
var bar_hp: ProgressBar
var lbl_streak: Label
var btn_combat: Button
var btn_speed: Button
var btn_mute: Button

var status_pill: PanelContainer
var lbl_status: Label
var _status_tween: Tween = null

var lbl_board_count: Label
var synergies_box: VBoxContainer

var insp_panel: PanelContainer
var inspector_title: Label
var btn_insp_close: Button
var inspector_box: VBoxContainer

var lbl_level: Label
var lbl_gold: Label
var bar_xp: ProgressBar
var btn_xp: Button
var btn_reroll: Button
var btn_lock: Button
var lbl_odds: Label
var shop_cards_box: HBoxContainer

var endgame_overlay: PanelContainer
var endgame_title: Label
var endgame_desc: Label

var hover_tooltip: PanelContainer
var tt_name: Label
var tt_origin_lbl: Label
var tt_role_lbl: Label
var tt_stats: Label
var tt_ability_name: Label
var tt_ability_desc: Label
var tt_star_bonus: Label

var _damage_refresh_acc: float = 0.0


func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0

	audio = AudioManager.new()
	add_child(audio)

	engine = GameEngine.new()
	engine.state_changed.connect(_refresh_ui)
	engine.status_message.connect(_on_status_message)
	engine.sfx_event.connect(func(kind: String): audio.play(kind))

	_build_ui()
	arena.engine_ref = engine
	engine.camera_shake_requested.connect(func(intensity: float): arena.add_camera_shake(intensity))
	engine.crowd_cheer.connect(func(intensity: float): arena.trigger_crowd_cheer(intensity))
	engine.sync_positions_from_arena(arena)
	_refresh_ui()


func _process(delta: float) -> void:
	engine.tick(delta)
	arena.sync_3d_scene(delta)

	if engine.phase == "combat":
		_damage_refresh_acc += delta
		if _damage_refresh_acc >= 0.2:
			_damage_refresh_acc = 0.0
			_refresh_inspector()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_D:
				engine.reroll_shop()
			KEY_F:
				engine.buy_xp()
			KEY_SPACE:
				if engine.phase == "prep":
					engine.start_combat()
			KEY_E:
				if engine.selected_uid != "":
					engine.sell_unit(engine.selected_uid)
			KEY_R:
				if arena != null:
					arena.reset_zoom()
			KEY_ESCAPE:
				if engine.selected_uid != "":
					engine.selected_uid = ""
					_refresh_inspector()


func _on_status_message(text: String, color: Color) -> void:
	if lbl_status == null or status_pill == null:
		return
	if _status_tween != null and _status_tween.is_valid():
		_status_tween.kill()
	lbl_status.text = text
	lbl_status.add_theme_color_override("font_color", color)
	status_pill.visible = true
	status_pill.modulate.a = 1.0
	_status_tween = create_tween()
	_status_tween.tween_interval(2.5)
	_status_tween.tween_property(status_pill, "modulate:a", 0.0, 0.55)
	_status_tween.tween_callback(func(): status_pill.visible = false)


# ================= ESTILOS DA HUD UNIFICADA =================

func _make_panel_style(bg: Color, border: Color = Color("#1e293b"), radius: int = 8) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(1)
	st.set_corner_radius_all(radius)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 7
	st.content_margin_bottom = 7
	return st


func _make_glass_style(alpha: float = 0.84, border: Color = Color("#f59e0b", 0.30), radius: int = 12) -> StyleBoxFlat:
	var st := _make_panel_style(Color(0.047, 0.063, 0.094, alpha), border, radius)
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	st.shadow_size = 8
	return st


func _style_button(btn: Button, bg: Color, border: Color, text_col: Color = Color.WHITE, radius: int = 7) -> void:
	var normal := _make_panel_style(bg, border, radius)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := _make_panel_style(bg.lightened(0.14), border.lightened(0.18), radius)
	hover.content_margin_left = 8
	hover.content_margin_right = 8
	hover.content_margin_top = 4
	hover.content_margin_bottom = 4
	var pressed := _make_panel_style(bg.darkened(0.12), border, radius)
	pressed.content_margin_left = 8
	pressed.content_margin_right = 8
	pressed.content_margin_top = 4
	pressed.content_margin_bottom = 4
	var disabled := _make_panel_style(Color("#1e293b", 0.55), Color("#334155", 0.45), radius)
	disabled.content_margin_left = 8
	disabled.content_margin_right = 8
	disabled.content_margin_top = 4
	disabled.content_margin_bottom = 4

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color("#64748b"))


func _style_bar(bar: ProgressBar, fill_col: Color) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#0b1220")
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)


# ================= CONSTRUÇÃO DA HUD FULLSCREEN ESTILO TFT =================

func _build_ui() -> void:
	# 0. ARENA 3D FULLSCREEN (100% da janela!)
	arena = TrackArena3D.new()
	arena.set_anchors_preset(Control.PRESET_FULL_RECT)
	arena.unit_selected.connect(func(uid: String):
		engine.selected_uid = uid
		_refresh_inspector()
	)
	arena.unit_hovered.connect(_on_unit_hovered)
	arena.unit_moved_to_grid.connect(func(uid: String, c: int, r: int): engine.move_unit_to_grid(uid, c, r))
	arena.unit_moved_to_bench.connect(func(uid: String, idx: int): engine.move_unit_to_bench(uid, idx))
	arena.unit_quick_toggled.connect(func(uid: String): engine.quick_toggle_unit(uid))
	arena.unit_sold.connect(func(uid: String): engine.sell_unit(uid))
	add_child(arena)

	# 1. PÍLULA SUPERIOR CENTRAL COMPACTA (Volta • HP • Sequência • ▶ LARGADA)
	var top_bar_wrap := HBoxContainer.new()
	top_bar_wrap.anchor_left = 0.0
	top_bar_wrap.anchor_right = 1.0
	top_bar_wrap.anchor_top = 0.0
	top_bar_wrap.offset_top = 10.0
	top_bar_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_bar_wrap)

	var top_pill := PanelContainer.new()
	top_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var top_style := _make_glass_style(0.84, Color("#f59e0b", 0.36), 20)
	top_style.content_margin_left = 16
	top_style.content_margin_right = 12
	top_style.content_margin_top = 5
	top_style.content_margin_bottom = 5
	top_pill.add_theme_stylebox_override("panel", top_style)
	top_bar_wrap.add_child(top_pill)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_pill.add_child(top_row)

	lbl_round = Label.new()
	lbl_round.add_theme_font_size_override("font_size", 13)
	lbl_round.add_theme_color_override("font_color", Color("#f8fafc"))
	top_row.add_child(lbl_round)

	var sep1 := VSeparator.new()
	top_row.add_child(sep1)

	var hp_wrap := HBoxContainer.new()
	hp_wrap.add_theme_constant_override("separation", 6)
	top_row.add_child(hp_wrap)

	lbl_hp = Label.new()
	lbl_hp.add_theme_font_size_override("font_size", 13)
	lbl_hp.add_theme_color_override("font_color", Color("#22c55e"))
	hp_wrap.add_child(lbl_hp)

	bar_hp = ProgressBar.new()
	bar_hp.custom_minimum_size = Vector2(92, 11)
	bar_hp.show_percentage = false
	bar_hp.max_value = 100
	bar_hp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_bar(bar_hp, Color("#22c55e"))
	hp_wrap.add_child(bar_hp)

	var sep2 := VSeparator.new()
	top_row.add_child(sep2)

	lbl_streak = Label.new()
	lbl_streak.add_theme_font_size_override("font_size", 12)
	lbl_streak.add_theme_color_override("font_color", Color("#94a3b8"))
	top_row.add_child(lbl_streak)

	btn_combat = Button.new()
	btn_combat.text = "▶ LARGADA"
	btn_combat.custom_minimum_size = Vector2(118, 28)
	_style_button(btn_combat, Color("#ea580c"), Color("#fb923c"), Color("#0b0f17"), 14)
	btn_combat.pressed.connect(func(): engine.start_combat())
	top_row.add_child(btn_combat)

	btn_speed = Button.new()
	btn_speed.text = "⚡ 1x"
	btn_speed.custom_minimum_size = Vector2(74, 28)
	btn_speed.visible = false
	_style_button(btn_speed, Color("#0e7490"), Color("#38bdf8"), Color.WHITE, 14)
	btn_speed.pressed.connect(func(): engine.toggle_combat_speed())
	top_row.add_child(btn_speed)

	# 1B. BOTÕES DISCRETOS NO CANTO SUPERIOR DIREITO (🔊 Som e ↻ Reiniciar)
	var util_row := HBoxContainer.new()
	util_row.anchor_left = 1.0
	util_row.anchor_right = 1.0
	util_row.anchor_top = 0.0
	util_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	util_row.offset_right = -12.0
	util_row.offset_top = 10.0
	util_row.add_theme_constant_override("separation", 6)
	util_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(util_row)

	btn_mute = Button.new()
	btn_mute.text = "🔊"
	btn_mute.tooltip_text = "Alternar Som"
	btn_mute.custom_minimum_size = Vector2(34, 32)
	_style_button(btn_mute, Color(0.05, 0.07, 0.10, 0.80), Color(1, 1, 1, 0.16), Color.WHITE, 10)
	btn_mute.pressed.connect(func():
		audio.muted = not audio.muted
		btn_mute.text = "🔇" if audio.muted else "🔊"
	)
	util_row.add_child(btn_mute)

	var btn_reset := Button.new()
	btn_reset.text = "↻"
	btn_reset.tooltip_text = "Reiniciar corrida"
	btn_reset.custom_minimum_size = Vector2(34, 32)
	_style_button(btn_reset, Color(0.05, 0.07, 0.10, 0.80), Color(1, 1, 1, 0.16), Color.WHITE, 10)
	btn_reset.pressed.connect(func():
		endgame_overlay.visible = false
		engine.reset()
	)
	util_row.add_child(btn_reset)

	# 1C. TOAST DISCRETO DE STATUS LOGO ABAIXO DA PÍLULA (2.5s, não bloqueia cliques)
	var status_wrap := HBoxContainer.new()
	status_wrap.anchor_left = 0.0
	status_wrap.anchor_right = 1.0
	status_wrap.anchor_top = 0.0
	status_wrap.offset_top = 56.0
	status_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	status_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(status_wrap)

	status_pill = PanelContainer.new()
	status_pill.visible = false
	status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sp_st := _make_glass_style(0.76, Color(1, 1, 1, 0.12), 12)
	sp_st.content_margin_left = 14
	sp_st.content_margin_right = 14
	sp_st.content_margin_top = 4
	sp_st.content_margin_bottom = 4
	status_pill.add_theme_stylebox_override("panel", sp_st)
	status_wrap.add_child(status_pill)

	lbl_status = Label.new()
	lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_status.add_theme_font_size_override("font_size", 12)
	status_pill.add_child(lbl_status)

	# 2A. SINERGIAS FLUTUANTES À ESQUERDA (pílulas compactas diretas, sem caixa gigante!)
	var left_col := VBoxContainer.new()
	left_col.anchor_left = 0.0
	left_col.anchor_top = 0.0
	left_col.offset_left = 12.0
	left_col.offset_top = 64.0
	left_col.custom_minimum_size = Vector2(182, 0)
	left_col.add_theme_constant_override("separation", 6)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left_col)

	var board_pill := PanelContainer.new()
	board_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	board_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bp_st := _make_glass_style(0.76, Color("#38bdf8", 0.35), 14)
	bp_st.content_margin_left = 10
	bp_st.content_margin_right = 10
	bp_st.content_margin_top = 4
	bp_st.content_margin_bottom = 4
	board_pill.add_theme_stylebox_override("panel", bp_st)
	left_col.add_child(board_pill)

	lbl_board_count = Label.new()
	lbl_board_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_board_count.add_theme_font_size_override("font_size", 12)
	lbl_board_count.add_theme_color_override("font_color", Color("#38bdf8"))
	board_pill.add_child(lbl_board_count)

	synergies_box = VBoxContainer.new()
	synergies_box.custom_minimum_size = Vector2(182, 0)
	synergies_box.add_theme_constant_override("separation", 5)
	synergies_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(synergies_box)

	# 2B. LADO DIREITO LIMPO (Card flutuante ao clicar num carro / Medidor de Dano no combate)
	insp_panel = PanelContainer.new()
	insp_panel.anchor_left = 1.0
	insp_panel.anchor_right = 1.0
	insp_panel.anchor_top = 0.0
	insp_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	insp_panel.offset_right = -12.0
	insp_panel.offset_top = 64.0
	insp_panel.custom_minimum_size = Vector2(236, 0)
	insp_panel.visible = false
	insp_panel.add_theme_stylebox_override("panel", _make_glass_style(0.86, Color("#38bdf8", 0.32), 12))
	add_child(insp_panel)

	var insp_col := VBoxContainer.new()
	insp_col.add_theme_constant_override("separation", 7)
	insp_panel.add_child(insp_col)

	var insp_hdr := HBoxContainer.new()
	insp_col.add_child(insp_hdr)

	inspector_title = Label.new()
	inspector_title.text = "TELEMETRIA"
	inspector_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_title.add_theme_font_size_override("font_size", 11)
	inspector_title.add_theme_color_override("font_color", Color("#94a3b8"))
	insp_hdr.add_child(inspector_title)

	btn_insp_close = Button.new()
	btn_insp_close.text = "✕"
	btn_insp_close.custom_minimum_size = Vector2(24, 22)
	_style_button(btn_insp_close, Color("#1e293b", 0.8), Color("#475569"), Color("#cbd5e1"), 6)
	btn_insp_close.pressed.connect(func():
		engine.selected_uid = ""
		_refresh_inspector()
	)
	insp_hdr.add_child(btn_insp_close)

	inspector_box = VBoxContainer.new()
	inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_box.add_theme_constant_override("separation", 6)
	insp_col.add_child(inspector_box)

	# 3. DOCK INFERIOR UNIFICADO ESTILO TFT (~990px centralizado no rodapé)
	var bot_wrap := HBoxContainer.new()
	bot_wrap.anchor_left = 0.0
	bot_wrap.anchor_right = 1.0
	bot_wrap.anchor_top = 1.0
	bot_wrap.anchor_bottom = 1.0
	bot_wrap.offset_top = -150.0
	bot_wrap.offset_bottom = -8.0
	bot_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	bot_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot_wrap)

	var shop_panel := PanelContainer.new()
	shop_panel.custom_minimum_size = Vector2(990, 142)
	shop_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var dock_st := _make_glass_style(0.88, Color("#f59e0b", 0.30), 14)
	dock_st.content_margin_left = 12
	dock_st.content_margin_right = 12
	dock_st.content_margin_top = 8
	dock_st.content_margin_bottom = 8
	shop_panel.add_theme_stylebox_override("panel", dock_st)
	bot_wrap.add_child(shop_panel)

	var shop_row := HBoxContainer.new()
	shop_row.add_theme_constant_override("separation", 10)
	shop_panel.add_child(shop_row)

	# Esquerda integrada do Dock: Ouro + Nível/XP + Botões + Probabilidades T1-T4
	var ctrl_col := VBoxContainer.new()
	ctrl_col.custom_minimum_size = Vector2(236, 0)
	ctrl_col.add_theme_constant_override("separation", 6)
	shop_row.add_child(ctrl_col)

	var lvl_gold_row := HBoxContainer.new()
	ctrl_col.add_child(lvl_gold_row)

	lbl_level = Label.new()
	lbl_level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_level.add_theme_font_size_override("font_size", 12)
	lbl_level.add_theme_color_override("font_color", Color("#f8fafc"))
	lvl_gold_row.add_child(lbl_level)

	lbl_gold = Label.new()
	lbl_gold.add_theme_font_size_override("font_size", 14)
	lbl_gold.add_theme_color_override("font_color", Color("#facc15"))
	lvl_gold_row.add_child(lbl_gold)

	bar_xp = ProgressBar.new()
	bar_xp.custom_minimum_size = Vector2(0, 10)
	bar_xp.show_percentage = false
	_style_bar(bar_xp, Color("#38bdf8"))
	ctrl_col.add_child(bar_xp)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 5)
	ctrl_col.add_child(btn_row)

	btn_xp = Button.new()
	btn_xp.text = "+4 XP (4g)"
	btn_xp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(btn_xp, Color("#1d4ed8"), Color("#38bdf8"), Color.WHITE)
	btn_xp.pressed.connect(func(): engine.buy_xp())
	btn_row.add_child(btn_xp)

	btn_reroll = Button.new()
	btn_reroll.text = "Reroll (2g)"
	btn_reroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(btn_reroll, Color("#a16207"), Color("#facc15"), Color.WHITE)
	btn_reroll.pressed.connect(func(): engine.reroll_shop())
	btn_row.add_child(btn_reroll)

	btn_lock = Button.new()
	btn_lock.text = "🔓"
	btn_lock.tooltip_text = "Travar Loja"
	btn_lock.custom_minimum_size = Vector2(34, 0)
	_style_button(btn_lock, Color("#1e293b"), Color("#475569"), Color.WHITE)
	btn_lock.pressed.connect(func(): engine.toggle_shop_lock())
	btn_row.add_child(btn_lock)

	lbl_odds = Label.new()
	lbl_odds.add_theme_font_size_override("font_size", 11)
	lbl_odds.add_theme_color_override("font_color", Color("#94a3b8"))
	ctrl_col.add_child(lbl_odds)

	var dock_sep := VSeparator.new()
	shop_row.add_child(dock_sep)

	# Direita integrada do Dock: 5 Cartas da Loja
	shop_cards_box = HBoxContainer.new()
	shop_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_cards_box.add_theme_constant_override("separation", 8)
	shop_row.add_child(shop_cards_box)

	# Modal discreto de fim de jogo (Vitória/Derrota)
	endgame_overlay = PanelContainer.new()
	endgame_overlay.visible = false
	endgame_overlay.custom_minimum_size = Vector2(370, 178)
	endgame_overlay.set_anchors_preset(Control.PRESET_CENTER)
	endgame_overlay.offset_left = -185
	endgame_overlay.offset_right = 185
	endgame_overlay.offset_top = -89
	endgame_overlay.offset_bottom = 89
	endgame_overlay.add_theme_stylebox_override("panel", _make_panel_style(Color("#0b1220", 0.96), Color("#facc15"), 14))
	add_child(endgame_overlay)

	var eg_col := VBoxContainer.new()
	eg_col.alignment = BoxContainer.ALIGNMENT_CENTER
	eg_col.add_theme_constant_override("separation", 10)
	endgame_overlay.add_child(eg_col)

	endgame_title = Label.new()
	endgame_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	endgame_title.add_theme_font_size_override("font_size", 22)
	eg_col.add_child(endgame_title)

	endgame_desc = Label.new()
	endgame_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	endgame_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	eg_col.add_child(endgame_desc)

	var btn_again := Button.new()
	btn_again.text = "JOGAR NOVAMENTE"
	btn_again.custom_minimum_size = Vector2(180, 36)
	btn_again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_button(btn_again, Color("#ea580c"), Color("#fb923c"), Color("#0b0f17"), 10)
	btn_again.pressed.connect(func():
		endgame_overlay.visible = false
		engine.reset()
	)
	eg_col.add_child(btn_again)

	# Tooltip flutuante ao passar o mouse sobre qualquer carro (pista, box ou loja!)
	hover_tooltip = PanelContainer.new()
	hover_tooltip.visible = false
	hover_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_tooltip.z_index = 100
	hover_tooltip.custom_minimum_size = Vector2(260, 0)
	hover_tooltip.add_theme_stylebox_override("panel", _make_panel_style(Color("#0b1220", 0.96), Color("#38bdf8"), 10))
	add_child(hover_tooltip)

	var tt_vb := VBoxContainer.new()
	tt_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_vb.add_theme_constant_override("separation", 4)
	hover_tooltip.add_child(tt_vb)

	tt_name = Label.new()
	tt_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_name.add_theme_font_size_override("font_size", 14)
	tt_name.add_theme_color_override("font_color", Color("#f8fafc"))
	tt_vb.add_child(tt_name)

	var tt_tr_row := HBoxContainer.new()
	tt_tr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_tr_row.add_theme_constant_override("separation", 10)
	tt_vb.add_child(tt_tr_row)

	tt_origin_lbl = Label.new()
	tt_origin_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_origin_lbl.add_theme_font_size_override("font_size", 11)
	tt_tr_row.add_child(tt_origin_lbl)

	tt_role_lbl = Label.new()
	tt_role_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_role_lbl.add_theme_font_size_override("font_size", 11)
	tt_tr_row.add_child(tt_role_lbl)

	tt_stats = Label.new()
	tt_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_stats.add_theme_font_size_override("font_size", 11)
	tt_stats.add_theme_color_override("font_color", Color("#cbd5e1"))
	tt_vb.add_child(tt_stats)

	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_vb.add_child(sep)

	tt_ability_name = Label.new()
	tt_ability_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_ability_name.add_theme_font_size_override("font_size", 12)
	tt_ability_name.add_theme_color_override("font_color", Color("#38bdf8"))
	tt_vb.add_child(tt_ability_name)

	tt_ability_desc = Label.new()
	tt_ability_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_ability_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	tt_ability_desc.custom_minimum_size = Vector2(252, 0)
	tt_ability_desc.add_theme_font_size_override("font_size", 11)
	tt_ability_desc.add_theme_color_override("font_color", Color("#e2e8f0"))
	tt_vb.add_child(tt_ability_desc)

	tt_star_bonus = Label.new()
	tt_star_bonus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_star_bonus.autowrap_mode = TextServer.AUTOWRAP_WORD
	tt_star_bonus.custom_minimum_size = Vector2(252, 0)
	tt_star_bonus.add_theme_font_size_override("font_size", 10)
	tt_star_bonus.add_theme_color_override("font_color", Color("#facc15"))
	tt_vb.add_child(tt_star_bonus)


# ================= ATUALIZAÇÃO DA HUD =================

func _refresh_ui() -> void:
	lbl_round.text = "VOLTA %d/%d" % [engine.round_num, GameData.MAX_ROUNDS]
	lbl_hp.text = "HP %d" % engine.player_hp
	bar_hp.value = engine.player_hp
	var hp_col := Color("#22c55e") if engine.player_hp > 50 else (Color("#f59e0b") if engine.player_hp > 25 else Color("#ef4444"))
	lbl_hp.add_theme_color_override("font_color", hp_col)
	_style_bar(bar_hp, hp_col)

	if engine.win_streak >= 2:
		lbl_streak.text = "🔥 %dV" % engine.win_streak
		lbl_streak.add_theme_color_override("font_color", Color("#f59e0b"))
	elif engine.lose_streak >= 2:
		lbl_streak.text = "❄ %dD" % engine.lose_streak
		lbl_streak.add_theme_color_override("font_color", Color("#38bdf8"))
	else:
		lbl_streak.text = "SEQ 0"
		lbl_streak.add_theme_color_override("font_color", Color("#64748b"))

	var interest: int = mini(5, int(engine.gold / 10))
	lbl_gold.text = "● %dg (+%d)" % [engine.gold, interest]

	btn_combat.visible = (engine.phase == "prep")
	btn_speed.visible = (engine.phase == "combat")
	btn_speed.text = "⚡ %dx" % engine.combat_speed

	lbl_board_count.text = "GRID %d / %d" % [engine.player_board.size(), engine.level]

	_refresh_synergies()
	_refresh_inspector()
	_refresh_shop()

	if engine.phase == "victory" or engine.phase == "defeat":
		endgame_overlay.visible = true
		endgame_title.text = "🏆 CAMPEÃO DA PISTA!" if engine.phase == "victory" else "💥 MOTOR FUNDIDO"
		endgame_desc.text = (
			"Você venceu todas as %d voltas com %d HP!" % [GameData.MAX_ROUNDS, engine.player_hp]
			if engine.phase == "victory"
			else "Você foi eliminado na Volta %d de %d." % [engine.round_num, GameData.MAX_ROUNDS]
		)


func _refresh_synergies() -> void:
	for child in synergies_box.get_children():
		child.queue_free()

	var syns: Array = engine.compute_synergies(engine.player_board)
	if syns.is_empty():
		return

	# Ordena por nível ativo (mais alto primeiro) e depois contagem
	syns.sort_custom(func(a, b):
		if a["active_tier"] != b["active_tier"]:
			return a["active_tier"] > b["active_tier"]
		return a["count"] > b["count"]
	)

	for s in syns:
		var t: Dictionary = s["trait"]
		var tier_idx: int = s["active_tier"]
		var is_active: bool = tier_idx >= 0
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg_col: Color = Color(0.06, 0.08, 0.12, 0.84) if is_active else Color(0.05, 0.06, 0.09, 0.62)
		var border_col: Color = t["color"] if is_active else Color(1, 1, 1, 0.12)
		var p_st := _make_panel_style(bg_col, border_col, 10)
		p_st.content_margin_left = 9
		p_st.content_margin_right = 9
		p_st.content_margin_top = 5
		p_st.content_margin_bottom = 5
		pill.add_theme_stylebox_override("panel", p_st)
		synergies_box.add_child(pill)

		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 1)
		pill.add_child(vb)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(row)

		var nm := Label.new()
		nm.text = "%s %s" % [t["icon"], t["name"]]
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm.add_theme_font_size_override("font_size", 11)
		nm.add_theme_color_override("font_color", t["color"] if is_active else Color("#94a3b8"))
		row.add_child(nm)

		var cnt := Label.new()
		cnt.text = "%d/3" % s["count"]
		cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cnt.add_theme_font_size_override("font_size", 11)
		cnt.add_theme_color_override("font_color", Color("#facc15") if tier_idx == 1 else (Color("#f8fafc") if is_active else Color("#64748b")))
		row.add_child(cnt)

		if is_active:
			var desc := Label.new()
			desc.text = t["tiers"][tier_idx]["summary"]
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD
			desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			desc.add_theme_font_size_override("font_size", 10)
			desc.add_theme_color_override("font_color", Color("#cbd5e1"))
			vb.add_child(desc)


func _refresh_inspector() -> void:
	for child in inspector_box.get_children():
		child.queue_free()

	var in_combat: bool = (engine.phase == "combat" or engine.phase == "round_end")
	if in_combat:
		insp_panel.visible = true
		btn_insp_close.visible = false
		inspector_title.text = "MEDIDOR DE DANO"
		var p_units: Array = []
		for u in engine.combat_units:
			if u["owner"] == "player":
				p_units.append(u)
		p_units.sort_custom(func(a, b): return a["damage_dealt"] > b["damage_dealt"])
		var max_d: float = 1.0
		for u in p_units:
			max_d = maxf(max_d, u["damage_dealt"])

		for u in p_units:
			var bp: Dictionary = engine.blueprints[u["blueprint_id"]]
			var row := VBoxContainer.new()
			row.add_theme_constant_override("separation", 2)
			inspector_box.add_child(row)

			var top := HBoxContainer.new()
			row.add_child(top)

			var n := Label.new()
			n.text = "%s %s" % [bp["name"], "★".repeat(u["star"])]
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			n.add_theme_font_size_override("font_size", 11)
			top.add_child(n)

			var v := Label.new()
			v.text = str(int(u["damage_dealt"]))
			v.add_theme_font_size_override("font_size", 11)
			v.add_theme_color_override("font_color", bp["primary"])
			top.add_child(v)

			var bar := ProgressBar.new()
			bar.custom_minimum_size = Vector2(0, 6)
			bar.show_percentage = false
			bar.max_value = max_d
			bar.value = u["damage_dealt"]
			_style_bar(bar, bp["primary"])
			row.add_child(bar)
		insp_panel.reset_size()
		return

	# Preparação: lado direito totalmente livre se nenhum carro estiver selecionado!
	var u = engine.find_visible_unit(engine.selected_uid) if engine.selected_uid != "" else null
	if u == null:
		insp_panel.visible = false
		return

	insp_panel.visible = true
	btn_insp_close.visible = true
	inspector_title.text = "TELEMETRIA DO CARRO"

	var bp: Dictionary = engine.blueprints[u["blueprint_id"]]
	var origin: Dictionary = engine.traits[bp["origin"]]
	var role: Dictionary = engine.traits[bp["role"]]

	var prev := CarPreview.new()
	prev.custom_minimum_size = Vector2(0, 56)
	prev.set_car(bp, u["star"], 1.18)
	inspector_box.add_child(prev)

	var nm := Label.new()
	nm.text = "%s  %s" % [bp["name"], "★".repeat(u["star"])]
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 14)
	inspector_box.add_child(nm)

	var tr_row := HBoxContainer.new()
	tr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tr_row.add_theme_constant_override("separation", 10)
	inspector_box.add_child(tr_row)

	var o_lbl := Label.new()
	o_lbl.text = "%s %s" % [origin["icon"], origin["name"]]
	o_lbl.add_theme_font_size_override("font_size", 11)
	o_lbl.add_theme_color_override("font_color", origin["color"])
	tr_row.add_child(o_lbl)

	var r_lbl := Label.new()
	r_lbl.text = "%s %s" % [role["icon"], role["name"]]
	r_lbl.add_theme_font_size_override("font_size", 11)
	r_lbl.add_theme_color_override("font_color", role["color"])
	tr_row.add_child(r_lbl)

	var stats := Label.new()
	stats.text = "HP: %d   |   ATK: %d\nVel.Atk: %.2f   |   Blind: %d\nAlcance: %d   |   Nitro: %d/%d" % [
		int(u["max_hp"]), int(u["atk"]), u["atk_speed"], int(u["armor"]),
		int(u["range"]), int(u["mana"]), int(u["max_mana"])
	]
	stats.add_theme_font_size_override("font_size", 11)
	stats.add_theme_color_override("font_color", Color("#e2e8f0"))
	inspector_box.add_child(stats)

	var ab_panel := PanelContainer.new()
	ab_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#111927"), origin["color"].darkened(0.25), 8))
	inspector_box.add_child(ab_panel)

	var ab_vb := VBoxContainer.new()
	ab_vb.add_theme_constant_override("separation", 3)
	ab_panel.add_child(ab_vb)

	var ab_t := Label.new()
	ab_t.text = "⚡ " + bp["ability_name"]
	ab_t.add_theme_font_size_override("font_size", 12)
	ab_t.add_theme_color_override("font_color", origin["color"])
	ab_vb.add_child(ab_t)

	var ab_d := Label.new()
	ab_d.text = bp["ability_desc"]
	ab_d.autowrap_mode = TextServer.AUTOWRAP_WORD
	ab_d.add_theme_font_size_override("font_size", 11)
	ab_d.add_theme_color_override("font_color", Color("#cbd5e1"))
	ab_vb.add_child(ab_d)

	var st_d_txt: String = bp.get("star_bonus_desc", "")
	if st_d_txt != "":
		var ab_st := Label.new()
		ab_st.text = st_d_txt
		ab_st.autowrap_mode = TextServer.AUTOWRAP_WORD
		ab_st.add_theme_font_size_override("font_size", 10)
		ab_st.add_theme_color_override("font_color", Color("#facc15"))
		ab_vb.add_child(ab_st)

	if u["owner"] == "player":
		var sell_val: int = GameData.get_sell_value(bp["cost"], u["star"])
		var btn_s := Button.new()
		btn_s.text = "VENDER (+%dg) [E]" % sell_val
		_style_button(btn_s, Color("#991b1b"), Color("#ef4444"), Color.WHITE)
		btn_s.pressed.connect(func(): engine.sell_unit(u["uid"]))
		inspector_box.add_child(btn_s)

	insp_panel.reset_size()


func _refresh_shop() -> void:
	var need: int = GameData.LEVEL_XP_TABLE.get(engine.level, 999)
	lbl_level.text = "Nv.%d • %s" % [engine.level, "MAX" if engine.level >= 8 else "%d/%d XP" % [engine.xp, need]]
	bar_xp.max_value = need
	bar_xp.value = need if engine.level >= 8 else engine.xp

	btn_xp.disabled = engine.level >= 8 or engine.gold < 4
	btn_reroll.disabled = engine.gold < 2
	btn_lock.text = "🔒" if engine.shop_locked else "🔓"

	var odds: Array = GameData.SHOP_ODDS.get(engine.level, GameData.SHOP_ODDS[8])
	lbl_odds.text = "T1:%d%%  T2:%d%%  T3:%d%%  T4:%d%%" % [odds[0], odds[1], odds[2], odds[3]]

	for child in shop_cards_box.get_children():
		child.queue_free()

	for i in range(engine.shop.size()):
		var bp_id = engine.shop[i]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		shop_cards_box.add_child(card)

		if bp_id == null:
			card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.06, 0.09, 0.55), Color("#1e293b"), 9))
			var sold := Label.new()
			sold.text = "VENDIDO"
			sold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sold.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			sold.add_theme_font_size_override("font_size", 11)
			sold.add_theme_color_override("font_color", Color("#475569"))
			card.add_child(sold)
			continue

		var bp: Dictionary = engine.blueprints[bp_id]
		var origin: Dictionary = engine.traits[bp["origin"]]
		var role: Dictionary = engine.traits[bp["role"]]
		var cost: int = bp["cost"]
		var owned: int = engine.count_owned_copies(bp_id)
		var border_col: Color = GameData.COST_COLORS[cost]
		var can_buy: bool = engine.gold >= cost
		var card_st := _make_panel_style(Color(0.08, 0.11, 0.17, 0.92), border_col, 9)
		card_st.border_width_top = 3
		card_st.content_margin_left = 8
		card_st.content_margin_right = 8
		card_st.content_margin_top = 5
		card_st.content_margin_bottom = 5
		card.add_theme_stylebox_override("panel", card_st)
		card.modulate = Color.WHITE if can_buy else Color(1, 1, 1, 0.52)

		var prev := CarPreview.new()
		prev.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prev.size_flags_vertical = Control.SIZE_EXPAND_FILL
		prev.custom_minimum_size = Vector2(0, 56)
		prev.set_car(bp, 1, 1.0)

		var btn := Button.new()
		btn.flat = true
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		var slot_idx := i
		btn.pressed.connect(func():
			_hide_tooltip()
			engine.buy_from_shop(slot_idx)
		)
		var bp_copy: Dictionary = bp
		var card_ref: Control = card
		var prev_ref: CarPreview = prev
		btn.mouse_entered.connect(func():
			prev_ref.set_spinning(true)
			var anchor_pos: Vector2 = card_ref.global_position + Vector2(card_ref.size.x * 0.5 - 135.0, -190.0)
			_show_tooltip(bp_copy, 1, bp_copy["hp"], bp_copy["atk"], bp_copy["atk_speed"], bp_copy["range"], bp_copy["max_mana"], anchor_pos)
		)
		btn.mouse_exited.connect(func():
			prev_ref.set_spinning(false)
			_hide_tooltip()
		)
		card.add_child(btn)

		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 2)
		card.add_child(vb)

		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(top)

		var nm := Label.new()
		nm.text = bp["name"]
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		nm.add_theme_font_size_override("font_size", 11)
		top.add_child(nm)

		var c_lbl := Label.new()
		c_lbl.text = "%dg" % cost
		c_lbl.add_theme_font_size_override("font_size", 11)
		c_lbl.add_theme_color_override("font_color", Color("#facc15"))
		top.add_child(c_lbl)

		vb.add_child(prev)

		var bot := HBoxContainer.new()
		bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bot.add_theme_constant_override("separation", 4)
		vb.add_child(bot)

		var grp_lbl := Label.new()
		grp_lbl.text = "%s%s" % [origin["icon"], origin["name"]]
		grp_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grp_lbl.clip_text = true
		grp_lbl.add_theme_font_size_override("font_size", 10)
		grp_lbl.add_theme_color_override("font_color", origin["color"])
		bot.add_child(grp_lbl)

		var cls_lbl := Label.new()
		cls_lbl.text = "%s%s" % [role["icon"], role["name"]]
		cls_lbl.add_theme_font_size_override("font_size", 10)
		cls_lbl.add_theme_color_override("font_color", role["color"])
		bot.add_child(cls_lbl)

		if owned % 3 == 2:
			var up := Label.new()
			up.text = "★★!"
			up.add_theme_font_size_override("font_size", 11)
			up.add_theme_color_override("font_color", Color("#facc15"))
			bot.add_child(up)
		elif owned % 3 == 1:
			var par := Label.new()
			par.text = "PAR"
			par.add_theme_font_size_override("font_size", 10)
			par.add_theme_color_override("font_color", Color("#38bdf8"))
			bot.add_child(par)


# ================= HOVER TOOLTIP DE HABILIDADES =================

func _on_unit_hovered(u: Variant, global_pos: Vector2) -> void:
	if u == null:
		_hide_tooltip()
		return
	var bp: Dictionary = engine.blueprints[u["blueprint_id"]]
	_show_tooltip(
		bp,
		u["star"],
		u["max_hp"],
		u["atk"],
		u["atk_speed"],
		u["range"],
		u["max_mana"],
		global_pos + Vector2(18, -125)
	)


func _show_tooltip(
	bp: Dictionary,
	star: int,
	hp_val: float,
	atk_val: float,
	as_val: float,
	rng_val: int,
	mana_val: float,
	screen_pos: Vector2
) -> void:
	var origin: Dictionary = engine.traits[bp["origin"]]
	var role: Dictionary = engine.traits[bp["role"]]

	tt_name.text = "%s  %s  (%dg)" % [bp["name"], "★".repeat(star), bp["cost"]]
	tt_origin_lbl.text = "%s %s" % [origin["icon"], origin["name"]]
	tt_origin_lbl.add_theme_color_override("font_color", origin["color"])
	tt_role_lbl.text = "%s %s" % [role["icon"], role["name"]]
	tt_role_lbl.add_theme_color_override("font_color", role["color"])
	tt_stats.text = "HP: %d  |  ATK: %d  |  Vel: %.2f  |  Alc: %d  |  Nitro: %d" % [
		int(hp_val), int(atk_val), as_val, rng_val, int(mana_val)
	]
	tt_ability_name.text = "⚡ " + bp["ability_name"]
	tt_ability_name.add_theme_color_override("font_color", origin["color"])
	tt_ability_desc.text = bp["ability_desc"]
	tt_star_bonus.text = bp.get("star_bonus_desc", "")
	tt_star_bonus.visible = tt_star_bonus.text != ""

	hover_tooltip.visible = true
	hover_tooltip.reset_size()
	var vp_rect: Vector2 = get_viewport_rect().size
	var tt_sz: Vector2 = hover_tooltip.get_combined_minimum_size()
	var px: float = clampf(screen_pos.x, 12.0, maxf(12.0, vp_rect.x - tt_sz.x - 12.0))
	var py: float = clampf(screen_pos.y, 52.0, maxf(52.0, vp_rect.y - tt_sz.y - 12.0))
	hover_tooltip.position = Vector2(px, py)


func _hide_tooltip() -> void:
	if hover_tooltip != null:
		hover_tooltip.visible = false
