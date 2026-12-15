extends Control

## Controlador principal do Turbo Tactics (Godot 4.3+).
## Layout estritamente sem sobreposições:
##  - Topo (46px): Barra de telemetria + mensagens de status (nunca tampa a pista!)
##  - Meio: [Sinergias 185px] | [Pista de Corrida + Pit Lane] | [Detalhes / Dano 220px]
##  - Rodapé (138px): Dock da Loja TFT (Nível/XP/Reroll + 5 Cartas)

var engine: GameEngine
var insp_panel: PanelContainer
var arena: TrackArena3D
var audio: AudioManager

# Referências de UI
var lbl_round: Label
var lbl_status: Label
var lbl_hp: Label
var bar_hp: ProgressBar
var lbl_gold: Label
var btn_combat: Button
var btn_speed: Button
var btn_mute: Button

var lbl_board_count: Label
var synergies_box: VBoxContainer
var inspector_title: Label
var inspector_box: VBoxContainer

var lbl_level: Label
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
var tt_traits: Label
var tt_stats: Label
var tt_ability_name: Label
var tt_ability_desc: Label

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


func _on_status_message(text: String, color: Color) -> void:
	if lbl_status != null:
		lbl_status.text = text
		lbl_status.add_theme_color_override("font_color", color)
		lbl_status.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_interval(2.5)
		tw.tween_property(lbl_status, "modulate:a", 0.0, 0.8)


# ================= CONSTRUÇÃO DA UI LIMPA =================

func _make_panel_style(bg: Color, border: Color = Color("#1e293b"), radius: int = 8) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(1)
	st.set_corner_radius_all(radius)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	return st


func _style_button(btn: Button, bg: Color, border: Color, text_col: Color = Color.WHITE) -> void:
	var normal := _make_panel_style(bg, border, 7)
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := _make_panel_style(bg.lightened(0.14), border.lightened(0.18), 7)
	hover.content_margin_top = 4
	hover.content_margin_bottom = 4
	var pressed := _make_panel_style(bg.darkened(0.12), border, 7)
	pressed.content_margin_top = 4
	pressed.content_margin_bottom = 4
	var disabled := _make_panel_style(Color("#1e293b", 0.55), Color("#334155", 0.45), 7)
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


func _glass(radius: int = 12) -> StyleBoxFlat:
	var st := _make_panel_style(Color(0.06, 0.07, 0.10, 0.62), Color(1, 1, 1, 0.10), radius)
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 6
	return st


func _build_ui() -> void:
	# Fundo base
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

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	# 1. BARRA SUPERIOR DE TELEMETRIA (46px)
	var top_panel := PanelContainer.new()
	top_panel.custom_minimum_size = Vector2(0, 40)
	top_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top_panel.add_theme_stylebox_override("panel", _glass(20))
	root.add_child(top_panel)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	top_panel.add_child(top_row)

	lbl_round = Label.new()
	lbl_round.add_theme_font_size_override("font_size", 13)
	lbl_round.add_theme_color_override("font_color", Color("#f8fafc"))
	top_row.add_child(lbl_round)

	# Feed de status integrado na barra superior (zero sobreposição na pista!)
	lbl_status = Label.new()
	lbl_status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_status.add_theme_font_size_override("font_size", 14)
	lbl_status.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl_status.add_theme_constant_override("outline_size", 6)
	root.add_child(lbl_status)

	# HP do Piloto
	var hp_wrap := HBoxContainer.new()
	hp_wrap.add_theme_constant_override("separation", 6)
	top_row.add_child(hp_wrap)

	lbl_hp = Label.new()
	lbl_hp.add_theme_font_size_override("font_size", 13)
	lbl_hp.add_theme_color_override("font_color", Color("#22c55e"))
	hp_wrap.add_child(lbl_hp)

	bar_hp = ProgressBar.new()
	bar_hp.custom_minimum_size = Vector2(88, 12)
	bar_hp.show_percentage = false
	bar_hp.max_value = 100
	bar_hp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_bar(bar_hp, Color("#22c55e"))
	hp_wrap.add_child(bar_hp)

	# Ouro
	lbl_gold = Label.new()
	lbl_gold.add_theme_font_size_override("font_size", 14)
	lbl_gold.add_theme_color_override("font_color", Color("#facc15"))
	top_row.add_child(lbl_gold)

	# Botão LARGADA / Velocidade
	btn_combat = Button.new()
	btn_combat.text = "▶ LARGADA"
	btn_combat.custom_minimum_size = Vector2(124, 30)
	_style_button(btn_combat, Color("#ea580c"), Color("#fb923c"), Color("#0b0f17"))
	btn_combat.pressed.connect(func(): engine.start_combat())
	top_row.add_child(btn_combat)

	btn_speed = Button.new()
	btn_speed.text = "⚡ 1x"
	btn_speed.custom_minimum_size = Vector2(74, 30)
	btn_speed.visible = false
	_style_button(btn_speed, Color("#0e7490"), Color("#38bdf8"), Color.WHITE)
	btn_speed.pressed.connect(func(): engine.toggle_combat_speed())
	top_row.add_child(btn_speed)

	btn_mute = Button.new()
	btn_mute.text = "🔊"
	btn_mute.tooltip_text = "Alternar Som"
	btn_mute.custom_minimum_size = Vector2(36, 30)
	_style_button(btn_mute, Color("#1e293b"), Color("#334155"), Color.WHITE)
	btn_mute.pressed.connect(func():
		audio.muted = not audio.muted
		btn_mute.text = "🔇" if audio.muted else "🔊"
	)
	top_row.add_child(btn_mute)

	var btn_reset := Button.new()
	btn_reset.text = "↻"
	btn_reset.tooltip_text = "Reiniciar corrida"
	btn_reset.custom_minimum_size = Vector2(36, 30)
	_style_button(btn_reset, Color("#1e293b"), Color("#334155"), Color.WHITE)
	btn_reset.pressed.connect(func():
		endgame_overlay.visible = false
		engine.reset()
	)
	top_row.add_child(btn_reset)

	# 2. ÁREA CENTRAL (3 COLUNAS LIMPAS)
	var mid_margin := MarginContainer.new()
	mid_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_margin.add_theme_constant_override("margin_left", 8)
	mid_margin.add_theme_constant_override("margin_right", 8)
	root.add_child(mid_margin)

	var mid_row := HBoxContainer.new()
	mid_row.add_theme_constant_override("separation", 8)
	mid_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_margin.add_child(mid_row)

	# 2A. PAINEL ESQUERDO: SINERGIAS
	var syn_panel := PanelContainer.new()
	syn_panel.custom_minimum_size = Vector2(176, 0)
	syn_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	syn_panel.add_theme_stylebox_override("panel", _glass())
	mid_row.add_child(syn_panel)

	var syn_col := VBoxContainer.new()
	syn_col.add_theme_constant_override("separation", 6)
	syn_panel.add_child(syn_col)

	var syn_hdr := HBoxContainer.new()
	syn_col.add_child(syn_hdr)

	var syn_ttl := Label.new()
	syn_ttl.text = "SINERGIAS"
	syn_ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	syn_ttl.add_theme_font_size_override("font_size", 12)
	syn_ttl.add_theme_color_override("font_color", Color("#94a3b8"))
	syn_hdr.add_child(syn_ttl)

	lbl_board_count = Label.new()
	lbl_board_count.add_theme_font_size_override("font_size", 12)
	lbl_board_count.add_theme_color_override("font_color", Color("#38bdf8"))
	syn_hdr.add_child(lbl_board_count)

	var syn_scroll := ScrollContainer.new()
	syn_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	syn_scroll.custom_minimum_size = Vector2(0, 250)
	syn_col.add_child(syn_scroll)

	synergies_box = VBoxContainer.new()
	synergies_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	synergies_box.add_theme_constant_override("separation", 6)
	syn_scroll.add_child(synergies_box)

	# 2B. CENTRO: PISTA DE CORRIDA + PIT LANE
	var arena_frame := Control.new()
	arena_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arena_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arena_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_row.add_child(arena_frame)

	# 2C. PAINEL DIREITO: DETALHES DO CARRO / MEDIDOR DE DANO
	insp_panel = PanelContainer.new()
	insp_panel.custom_minimum_size = Vector2(224, 0)
	insp_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	insp_panel.visible = false
	insp_panel.add_theme_stylebox_override("panel", _glass())
	mid_row.add_child(insp_panel)

	var insp_col := VBoxContainer.new()
	insp_col.add_theme_constant_override("separation", 8)
	insp_panel.add_child(insp_col)

	inspector_title = Label.new()
	inspector_title.text = "TELEMETRIA"
	inspector_title.add_theme_font_size_override("font_size", 12)
	inspector_title.add_theme_color_override("font_color", Color("#94a3b8"))
	insp_col.add_child(inspector_title)

	var insp_scroll := ScrollContainer.new()
	insp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_scroll.custom_minimum_size = Vector2(0, 300)
	insp_col.add_child(insp_scroll)

	inspector_box = VBoxContainer.new()
	inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_box.add_theme_constant_override("separation", 8)
	insp_scroll.add_child(inspector_box)

	# 3. RODAPÉ: LOJA TFT (136px)
	var shop_panel := PanelContainer.new()
	shop_panel.custom_minimum_size = Vector2(980, 136)
	shop_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	shop_panel.add_theme_stylebox_override("panel", _glass(14))
	root.add_child(shop_panel)

	var shop_row := HBoxContainer.new()
	shop_row.add_theme_constant_override("separation", 10)
	shop_panel.add_child(shop_row)

	# Controles de Nível, XP e Reroll
	var ctrl_col := VBoxContainer.new()
	ctrl_col.custom_minimum_size = Vector2(220, 0)
	ctrl_col.add_theme_constant_override("separation", 6)
	shop_row.add_child(ctrl_col)

	lbl_level = Label.new()
	lbl_level.add_theme_font_size_override("font_size", 13)
	ctrl_col.add_child(lbl_level)

	bar_xp = ProgressBar.new()
	bar_xp.custom_minimum_size = Vector2(0, 10)
	bar_xp.show_percentage = false
	_style_bar(bar_xp, Color("#38bdf8"))
	ctrl_col.add_child(bar_xp)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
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
	btn_lock.custom_minimum_size = Vector2(36, 0)
	_style_button(btn_lock, Color("#1e293b"), Color("#334155"), Color.WHITE)
	btn_lock.pressed.connect(func(): engine.toggle_shop_lock())
	btn_row.add_child(btn_lock)

	lbl_odds = Label.new()
	lbl_odds.add_theme_font_size_override("font_size", 11)
	lbl_odds.add_theme_color_override("font_color", Color("#94a3b8"))
	ctrl_col.add_child(lbl_odds)

	# 5 Cartas da Loja
	shop_cards_box = HBoxContainer.new()
	shop_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_cards_box.add_theme_constant_override("separation", 8)
	shop_row.add_child(shop_cards_box)

	# Modal discreto de fim de jogo (só aparece em Vitória/Derrota)
	endgame_overlay = PanelContainer.new()
	endgame_overlay.visible = false
	endgame_overlay.custom_minimum_size = Vector2(360, 170)
	endgame_overlay.set_anchors_preset(Control.PRESET_CENTER)
	endgame_overlay.offset_left = -180
	endgame_overlay.offset_right = 180
	endgame_overlay.offset_top = -85
	endgame_overlay.offset_bottom = 85
	endgame_overlay.add_theme_stylebox_override("panel", _make_panel_style(Color("#0f172a", 0.96), Color("#facc15"), 12))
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

	tt_traits = Label.new()
	tt_traits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_traits.add_theme_font_size_override("font_size", 11)
	tt_traits.add_theme_color_override("font_color", Color("#94a3b8"))
	tt_vb.add_child(tt_traits)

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
	tt_ability_desc.custom_minimum_size = Vector2(240, 0)
	tt_ability_desc.add_theme_font_size_override("font_size", 11)
	tt_ability_desc.add_theme_color_override("font_color", Color("#e2e8f0"))
	tt_vb.add_child(tt_ability_desc)


# ================= ATUALIZAÇÃO DA UI =================

func _refresh_ui() -> void:
	lbl_round.text = "Volta %d / %d" % [engine.round_num, GameData.MAX_ROUNDS]
	lbl_hp.text = "HP %d" % engine.player_hp
	bar_hp.value = engine.player_hp
	var interest: int = mini(5, int(engine.gold / 10))
	lbl_gold.text = "● %dg (+%d)" % [engine.gold, interest]

	btn_combat.visible = (engine.phase == "prep")
	btn_speed.visible = (engine.phase == "combat")
	btn_speed.text = "⚡ %dx" % engine.combat_speed

	lbl_board_count.text = "%d / %d" % [engine.player_board.size(), engine.level]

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
		var empty := Label.new()
		empty.text = "Arraste carros do Box para o grid de largada azul."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD
		empty.add_theme_font_size_override("font_size", 11)
		empty.add_theme_color_override("font_color", Color("#64748b"))
		synergies_box.add_child(empty)
		return

	for s in syns:
		var t: Dictionary = s["trait"]
		var tier_idx: int = s["active_tier"]
		var card := PanelContainer.new()
		var border: Color = t["color"] if tier_idx >= 0 else Color("#1e293b")
		card.add_theme_stylebox_override("panel", _make_panel_style(Color("#162032"), border, 6))
		synergies_box.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		card.add_child(vb)

		var row := HBoxContainer.new()
		vb.add_child(row)

		var nm := Label.new()
		nm.text = "%s %s" % [t["icon"], t["name"]]
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.add_theme_font_size_override("font_size", 12)
		nm.add_theme_color_override("font_color", t["color"] if tier_idx >= 0 else Color("#94a3b8"))
		row.add_child(nm)

		var cnt := Label.new()
		cnt.text = "%d/3" % s["count"]
		cnt.add_theme_font_size_override("font_size", 12)
		cnt.add_theme_color_override("font_color", Color("#facc15") if tier_idx == 1 else Color("#e2e8f0"))
		row.add_child(cnt)

		var desc := Label.new()
		var summary: String = t["tiers"][tier_idx]["summary"] if tier_idx >= 0 else t["tiers"][0]["summary"]
		desc.text = summary
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD
		desc.add_theme_font_size_override("font_size", 10)
		desc.add_theme_color_override("font_color", Color("#cbd5e1") if tier_idx >= 0 else Color("#64748b"))
		vb.add_child(desc)


func _refresh_inspector() -> void:
	for child in inspector_box.get_children():
		child.queue_free()
	var _in_combat: bool = engine.phase == "combat" or engine.phase == "round_end"
	var _has_sel: bool = engine.selected_uid != "" and engine.find_visible_unit(engine.selected_uid) != null
	insp_panel.visible = _in_combat or _has_sel

	if engine.phase == "combat" or engine.phase == "round_end":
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
			row.add_theme_constant_override("separation", 3)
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
			bar.custom_minimum_size = Vector2(0, 7)
			bar.show_percentage = false
			bar.max_value = max_d
			bar.value = u["damage_dealt"]
			row.add_child(bar)
		return

	inspector_title.text = "TELEMETRIA DO CARRO"
	var u = engine.find_visible_unit(engine.selected_uid) if engine.selected_uid != "" else null
	if u == null:
		var hint := Label.new()
		hint.text = "Clique em qualquer carro da pista ou do Box para ver atributos e habilidade.\n\nAtalhos:\n• D: Atualizar loja\n• F: Comprar XP\n• Espaço: Largada\n• E: Vender carro\n• Duplo-clique: Mover rápido"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD
		hint.add_theme_font_size_override("font_size", 11)
		hint.add_theme_color_override("font_color", Color("#94a3b8"))
		inspector_box.add_child(hint)
		return

	var bp: Dictionary = engine.blueprints[u["blueprint_id"]]
	var origin: Dictionary = engine.traits[bp["origin"]]
	var role: Dictionary = engine.traits[bp["role"]]

	var prev := CarPreview.new()
	prev.custom_minimum_size = Vector2(0, 54)
	prev.set_car(bp, u["star"], 1.18)
	inspector_box.add_child(prev)

	var nm := Label.new()
	nm.text = "%s  %s" % [bp["name"], "★".repeat(u["star"])]
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 14)
	inspector_box.add_child(nm)

	var tr := Label.new()
	tr.text = "%s %s  •  %s %s" % [origin["icon"], origin["name"], role["icon"], role["name"]]
	tr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tr.add_theme_font_size_override("font_size", 11)
	tr.add_theme_color_override("font_color", Color("#94a3b8"))
	inspector_box.add_child(tr)

	var stats := Label.new()
	stats.text = "HP: %d   |   ATK: %d\nVel.Atk: %.2f   |   Blind: %d\nAlcance: %d   |   Nitro: %d/%d" % [
		int(u["max_hp"]), int(u["atk"]), u["atk_speed"], int(u["armor"]),
		int(u["range"]), int(u["mana"]), int(u["max_mana"])
	]
	stats.add_theme_font_size_override("font_size", 11)
	stats.add_theme_color_override("font_color", Color("#e2e8f0"))
	inspector_box.add_child(stats)

	var ab_panel := PanelContainer.new()
	ab_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#162032"), Color("#334155"), 6))
	inspector_box.add_child(ab_panel)

	var ab_vb := VBoxContainer.new()
	ab_vb.add_theme_constant_override("separation", 4)
	ab_panel.add_child(ab_vb)

	var ab_t := Label.new()
	ab_t.text = "⚡ " + bp["ability_name"]
	ab_t.add_theme_font_size_override("font_size", 12)
	ab_t.add_theme_color_override("font_color", Color("#38bdf8"))
	ab_vb.add_child(ab_t)

	var ab_d := Label.new()
	ab_d.text = bp["ability_desc"]
	ab_d.autowrap_mode = TextServer.AUTOWRAP_WORD
	ab_d.add_theme_font_size_override("font_size", 11)
	ab_d.add_theme_color_override("font_color", Color("#cbd5e1"))
	ab_vb.add_child(ab_d)

	if u["owner"] == "player":
		var sell_val: int = GameData.get_sell_value(bp["cost"], u["star"])
		var btn_s := Button.new()
		btn_s.text = "VENDER (+%dg) [E]" % sell_val
		btn_s.pressed.connect(func(): engine.sell_unit(u["uid"]))
		inspector_box.add_child(btn_s)


func _refresh_shop() -> void:
	var need: int = GameData.LEVEL_XP_TABLE.get(engine.level, 999)
	lbl_level.text = "Nível %d   •   %s" % [engine.level, "MAX" if engine.level >= 8 else "%d/%d XP" % [engine.xp, need]]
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
			card.add_theme_stylebox_override("panel", _make_panel_style(Color("#0b1220"), Color("#1e293b"), 8))
			var sold := Label.new()
			sold.text = "VENDIDO"
			sold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sold.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			sold.add_theme_font_size_override("font_size", 11)
			sold.add_theme_color_override("font_color", Color("#475569"))
			card.add_child(sold)
			continue

		var bp: Dictionary = engine.blueprints[bp_id]
		var cost: int = bp["cost"]
		var owned: int = engine.count_owned_copies(bp_id)
		var border_col: Color = GameData.COST_COLORS[cost]
		var can_buy: bool = engine.gold >= cost
		card.add_theme_stylebox_override("panel", _make_panel_style(Color("#162032"), border_col, 8))
		card.modulate = Color.WHITE if can_buy else Color(1, 1, 1, 0.55)

		var prev := CarPreview.new()
		prev.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prev.size_flags_vertical = Control.SIZE_EXPAND_FILL
		prev.custom_minimum_size = Vector2(0, 52)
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
			var anchor_pos: Vector2 = card_ref.global_position + Vector2(card_ref.size.x * 0.5 - 130.0, -160.0)
			_show_tooltip(bp_copy, 1, bp_copy["hp"], bp_copy["atk"], bp_copy["atk_speed"], bp_copy["range"], bp_copy["max_mana"], anchor_pos)
		)
		btn.mouse_exited.connect(func():
			prev_ref.set_spinning(false)
			_hide_tooltip()
		)
		card.add_child(btn)

		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 3)
		card.add_child(vb)

		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(top)

		var nm := Label.new()
		nm.text = bp["name"]
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		nm.add_theme_font_size_override("font_size", 12)
		top.add_child(nm)

		var c_lbl := Label.new()
		c_lbl.text = "%dg" % cost
		c_lbl.add_theme_font_size_override("font_size", 12)
		c_lbl.add_theme_color_override("font_color", Color("#facc15"))
		top.add_child(c_lbl)

		vb.add_child(prev)

		var bot := HBoxContainer.new()
		bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(bot)

		var origin: Dictionary = engine.traits[bp["origin"]]
		var role: Dictionary = engine.traits[bp["role"]]
		var tr_lbl := Label.new()
		tr_lbl.text = "%s %s • %s" % [origin["icon"], origin["name"], role["name"]]
		tr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr_lbl.clip_text = true
		tr_lbl.add_theme_font_size_override("font_size", 10)
		tr_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
		bot.add_child(tr_lbl)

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
		global_pos + Vector2(18, -110)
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
	tt_traits.text = "%s %s   •   %s %s" % [origin["icon"], origin["name"], role["icon"], role["name"]]
	tt_stats.text = "HP: %d  |  ATK: %d  |  Vel: %.2f  |  Alc: %d  |  Nitro: %d" % [
		int(hp_val), int(atk_val), as_val, rng_val, int(mana_val)
	]
	tt_ability_name.text = "⚡ " + bp["ability_name"]
	tt_ability_desc.text = bp["ability_desc"]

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
