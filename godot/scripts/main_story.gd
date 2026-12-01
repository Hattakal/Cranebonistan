## main_story.gd — founding the party, and the ending (the column and the profile).
extends "res://scripts/main_places.gd"
# ---------- Founding the party (a new game) ----------

func _founding_sheet() -> void:
	_founding = true
	var t0: Dictionary = G.PARTY_TEMPLATES[0]
	_found = {"template": t0.id, "partyName": t0.name, "leaderName": t0.leader, "manifesto": t0.manifesto.duplicate(),
		"color": t0.color, "emblem": t0.emblem, "portrait": int(t0.portrait), "home": ""}
	var p = _paper(1000, false)
	_founding_build(p)

func _founding_pick(t: Dictionary) -> void:
	_found.template = t.id
	if t.id != "custom":
		_found.partyName = t.name; _found.leaderName = t.leader
		_found.manifesto = t.manifesto.duplicate()
		_found.color = t.color; _found.emblem = t.emblem; _found.portrait = int(t.portrait)

func _founding_build(p: Paper) -> void:
	var keep_scroll: int = p._scroll.scroll_vertical
	p.clear()
	p.kicker("A new party")
	p.heading("Founding night", 42)
	p.text("Until last month you were a mayor, and a member of somebody else's party. You walked out. Tonight, in a back room above a print shop, you start your own: four years to become the largest party in the National Assembly.", 17)
	var mods: Array = Mods.enabled()
	if mods.size(): p.small("Mods: " + ", ".join(mods.map(func(m): return "%s %s" % [m.name, m.version])), Look.RED)
	# 1. who you are
	p.step("One", "Who are you?")
	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	for t in G.PARTY_TEMPLATES:
		var on: bool = _found.template == t.id
		var c = p.card("index", func(box):
			box.add_child(Look.label(("✓ " if on else "") + (t.name if t.name != "" else "Your own party"), "display", 20, Look.RED if on else Look.INK))
			box.add_child(Look.caps(t.tagline, 11, Look.MUTED, 1))
			if t.get("pitch", "") != "": box.add_child(Look.label(t.pitch, "body", 13, Look.INK, true)),
			func():
				_founding_pick(t)
				_founding_build(p))
		c.custom_minimum_size.x = 290
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.v.remove_child(c)
		grid.add_child(c)
	p.add(grid)
	var names = HBoxContainer.new()
	names.add_theme_constant_override("separation", 16)
	for f in [["Party", "partyName"], ["Leader", "leaderName"]]:
		var col = VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(Look.caps(f[0], 11, Look.MUTED, 2))
		var le = LineEdit.new()
		le.text = _found[f[1]]
		le.max_length = 32
		le.add_theme_font_override("font", Look.font("news"))
		le.add_theme_font_size_override("font_size", Look.fs(18))
		le.add_theme_color_override("font_color", Look.INK)
		le.add_theme_stylebox_override("normal", Look.box(Color(1, 1, 1, 0.5), 0, Look.INK, 1, 0, 8))
		le.add_theme_stylebox_override("focus", Look.box(Color(1, 1, 1, 0.8), 0, Look.RED, 1, 0, 8))
		var key: String = f[1]
		le.text_changed.connect(func(tx): _found[key] = tx)
		col.add_child(le)
		names.add_child(col)
	p.add(names)
	# 2. the manifesto
	p.step("Two", "What do you stand for?")
	p.small("One stance on each issue. Later, drifting one stance away from it costs a little; further than that, voters punish it.")
	var point = {}
	for ax in G.AXES:
		var cur: int = int(_found.manifesto.get(ax.id, 2))
		point[ax.id] = G.C.stanceCenters[cur]
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lab = Look.label(ax.issue, "body_bold", 14, Look.INK)
		lab.custom_minimum_size.x = 210
		row.add_child(lab)
		for i in ax.stances.size():
			var axid: String = ax.id
			var b = p.button(ax.stances[i], func():
				_found.manifesto[axid] = i
				_founding_build(p), i == cur)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", Look.fs(12))
			row.add_child(b)
		p.add(row)
	p.add(Look.label("Voters will see you as: %s" % G.view_label(point), "body_bold", 15, Look.RED, true))
	# 3. home
	p.step("Three", "Where were you mayor?")
	var mino = Game.by_id(G.REGIONS, "alinni")
	var minp = Game.by_id(G.NATIONALITIES, "alinnian")
	p.small("Your old city is your head start: people across its region know you and like you, and the party opens with an office there.%s" % ((" %s's cities are not open to you: %s elect their own minority leaders." % [mino.name, minp.plural]) if mino and minp else ""))
	for r in G.REGIONS:
		var cities: Array = G.home_cities().filter(func(c): return c.area == r.id)
		if cities.is_empty(): continue
		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lab = Look.label(r.name, "body_bold", 14, Look.INK)
		lab.custom_minimum_size.x = 210
		row.add_child(lab)
		for c in cities:
			var nm: String = c.name
			row.add_child(p.button(nm + (" ★" if nm == G.MAP.capital else ""), func():
				_found.home = nm
				_founding_build(p), _found.home == nm))
		p.add(row)
	# found it
	var can_go: bool = _found.home != ""
	var go = p.button("Found the party" if can_go else "Choose your city first", func():
		var opts: Dictionary = _found.duplicate(true)
		opts.erase("template")
		if str(opts.partyName).strip_edges() == "": opts.partyName = "New Dawn Movement"
		if str(opts.leaderName).strip_edges() == "": opts.leaderName = "Dorin Vask"
		S = G.new_game(opts)
		_founding = false
		_snap = null   # so Carlos greets the new party
		_done(p), true, not can_go)
	p.actions([go])
	await get_tree().process_frame
	p._scroll.scroll_vertical = keep_scroll


## The ending: an opinion column on the campaign (the columnist: coalition.json COLUMN).
## The end of the game: two papers. Page one is the paper on your side, page two the one
## against you, with the record: promises broken, the same argument both ways, promises the
## experts called impossible, money from the people your words attacked (data/papers.json ENDING).
func _profile_sheet() -> void:
	_friendly_page(_paper(860, false))

func _end_fill() -> Dictionary:
	var you: Dictionary = G.player_party(S)
	return {"party": you.name, "leader": you.leader, "home": S.home if String(S.get("home", "")) != "" else "a small town", "country": G.COUNTRY.name}

func _paper_info(id: String) -> Dictionary:
	var pd: Dictionary = Mods.data("papers")
	for x in pd.get("PAPERS", []):
		if x.id == id: return x
	return pd.get("DEFAULT", {})

func _end_masthead(p: Paper, o, kicker: String) -> void:
	var name: String = String(o.name) if o else "The Evening Paper"
	p.masthead(String(_paper_info(String(o.id) if o else "").get("motto", "")), name, "%s · %s" % [kicker, G.date_label(S.week, false)])

## The result in one paragraph: share, seats, rank, and who governs now.
func _result_para() -> String:
	var you: Dictionary = G.player_party(S)
	var r: Dictionary = S.result
	var tot: float = G.dsum(r.votes)
	var share: float = float(r.votes.get("player", 0)) / tot * 100 if tot > 0 else 0.0
	var seats: int = int(r.seats.national.get("player", 0))
	var rank: int = r.ranking.find("player") + 1
	var ords = ["", "the largest party", "second", "third", "fourth", "fifth", "sixth", "seventh"]
	var para: String = "%s took %s%% of the vote and %d of the %d seats%s." % [you.name, Game.fmt1(share), seats, int(G.C.seats), (", " + (ords[rank] if rank == 1 else "%s largest" % ords[mini(rank, ords.size() - 1)])) if seats > 0 else ""]
	var gov = r.get("coalition", {}).get("government")
	if gov:
		var pm = ""
		for c in gov.cabinet:
			if c.ministry == "pm": pm = c.party
		var names: Array = gov.members.map(func(id): return "you" if id == "player" else String(G.party_of(S, id).name))
		var pmp = G.party_of(S, pm)
		para += " The new government is %s, with %s as Prime Minister." % [("%s alone" % names[0]) if names.size() == 1 else "a coalition of " + Game.and_list(names), "you" if pm == "player" else ("%s of the %s" % [pmp.leader, pmp.short]) if pmp else "nobody yet"]
	elif r.has("coalition"): para += " Nobody could put a government together."
	return para

func _friendly_page(p: Paper) -> void:
	p.clear()
	var E: Dictionary = Mods.data("papers").get("ENDING", {}).get("friendly", {})
	var you: Dictionary = G.player_party(S)
	var fill: Dictionary = _end_fill()
	var kind: String = G.result_kind(S)
	var pr: Dictionary = G.build_profile(S)
	var praise: Dictionary = G.paper_praise(S)
	_end_masthead(p, G.friendly_outlet(S), String(E.get("kicker", "")))
	p.heading(String(E.get("headlines", {}).get(kind, "")).format(fill), 40)
	p.text(String(E.get("ledes", {}).get(kind, "")).format(fill), 19, "news_italic")
	p.text(_result_para(), 17)
	if pr.signature:
		p.add(Look.caps(String(E.get("quote", "")).format(fill), 12, Look.MUTED, 2))
		p.quote(pr.signature.text, "%s, %s" % [you.leader, G.date_label(pr.signature.week, false)])
	var fl = S.get("flagship", {})
	if typeof(fl) == TYPE_DICTIONARY and not fl.is_empty(): p.boxed("On every poster", "“%s”" % String(fl.quote).trim_prefix("\"").trim_suffix("\""))
	if praise.kept.size():
		p.add(Look.caps(String(E.get("kept", "")).format(fill), 12, Look.MUTED, 2))
		for t in praise.kept: p.text("• " + t, 16)
	if praise.promises.size():
		p.add(Look.caps(String(E.get("promises", "")).format(fill), 12, Look.MUTED, 2))
		for t in praise.promises: p.text("• " + t, 16)
	var bits = []
	if praise.region != "": bits.append(String(E.get("region", "")).format(fill.merged({"region": praise.region, "share": Game.jround(praise.regionShare * 100)})))
	if praise.owned.size(): bits.append(String(E.get("owned", "")).format(fill.merged({"list": Game.and_list(praise.owned)})))
	if praise.memes > 0: bits.append(String(E.get("memesOne" if praise.memes == 1 else "memes", "")).format(fill.merged({"n": praise.memes})))
	if bits.size(): p.text(" ".join(bits), 16)
	p.actions([p.button("What the other papers say  →", func(): _hostile_page(p))])
	p.top()

func _hostile_page(p: Paper) -> void:
	p.clear()
	var H: Dictionary = Mods.data("papers").get("ENDING", {}).get("hostile", {})
	var you: Dictionary = G.player_party(S)
	var fill: Dictionary = _end_fill()
	var pr: Dictionary = G.build_profile(S)
	var ch: Dictionary = G.paper_charges(S)
	var r: Dictionary = S.result
	var fo = G.friendly_outlet(S)
	_end_masthead(p, G.hostile_outlet(S, String(fo.id) if fo else ""), String(H.get("kicker", "")))
	var oc: Dictionary = G.COALITION.get("OUTCOMES", {}).get(r.get("coalition", {}).get("outcome", ""), {})
	p.heading(String(oc.get("headline", pr.headline)).format(fill) if oc.has("headline") else String(pr.headline).capitalize(), 40)
	if oc.has("line"): p.text(String(oc.line).format(fill), 19, "news_italic")
	p.text("Four years ago almost nobody had heard of %s. This paper's verdict: %s. %s" % [you.leader, pr.archetype.title, pr.archetype.line], 17)
	var any = false
	if ch.broken.size():
		any = true
		p.rule(1)
		p.add(Look.caps(String(H.get("broken", "")), 12, Look.RED, 2))
		for b in ch.broken:
			p.add(Look.label("“%s”" % b.promise, "news_bold", 19, Look.INK, true))
			if String(b.broke.text) != "": p.add(_said_pair(b.made.merged({"spoken": true}), b.broke.merged({"spoken": true}), null))
	if ch.same.size():
		any = true
		p.rule(1)
		p.add(Look.caps(String(H.get("same", "")), 12, Look.RED, 2))
		for c in ch.same:
			var ax = Game.by_id(G.AXES, c.axis)
			var side_of = func(q) -> String: return (ax.left if float(q.shift[c.axis]) < 0 else ax.right).to_lower()
			p.add(Look.label("On %s: first %s, then %s." % [String(c.first.title), side_of.call(c.first), side_of.call(c.second)], "news_bold", 19, Look.INK, true))
			p.add(_said_pair(c.first, c.second, side_of))
	if ch.improbable.size():
		any = true
		p.rule(1)
		p.add(Look.caps(String(H.get("improbable", "")), 12, Look.RED, 2))
		for x in ch.improbable: p.text(String(H.get("improbableLine", "{text}")).format(fill.merged({"text": x.text})) + " Asked about it: “%s”" % String(x.answer), 17)
	if ch.money.size():
		any = true
		p.rule(1)
		var foreign_only: bool = ch.money.all(func(m): return m.foreign)
		p.add(Look.caps(String(H.get("moneyForeign" if foreign_only else "money", "")), 12, Look.RED, 2))
		for m in ch.money:
			p.add(Look.label(String(H.get("moneyLine", "")).format({"amount": Game.fmt1(m.amount), "source": m.source}) + " (%s)" % G.date_label(m.week, false), "news_bold", 18, Look.INK, true))
			p.quote(String(m.quote.text).trim_prefix("\"").trim_suffix("\""), "%s, %s" % [you.leader, G.date_label(int(m.quote.week), false)])
	if pr.blamed.size():
		any = true
		p.text(String(H.get("blamed", "")).format(fill.merged({"list": ", ".join(pr.blamed)})), 15)
	if not any: p.text(String(H.get("clean", "")).format(fill), 17, "news_italic")
	if pr.crisis: p.text("The crisis: %s.%s" % [pr.crisis.name, " %s's own campaign helped bring it about." % you.leader if pr.crisis.blamed else ""], 15)
	var pl = func(n: int, w: String) -> String: return "%d %s%s" % [n, w, "" if n == 1 else "s"]
	p.small("Speaking style: %s · %s · %s · %s" % [pr.style, pl.call(pr.statements, "statement"), pl.call(pr.memes, "viral moment"), pl.call(pr.gaffes, "gaffe")], Look.INK)
	p.actions([p.button("←  The friendly paper", func(): _friendly_page(p), false), p.button("Found a new party", func():
		p.close()
		_founding_sheet(), false), p.button("Close", func(): p.close())])
	p.top()

## Two things the leader said, side by side: what came first and what came later.
func _said_pair(first: Dictionary, second: Dictionary, side_of) -> Control:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var cols = [[first, "Then"], [second, "Later"]]
	for i in 2:
		var q: Dictionary = cols[i][0]
		var box = PanelContainer.new()
		var sb = Look.box(Color(Look.RED, 0.06) if i == 1 else Color(0, 0, 0, 0.04), 0, Look.RED if i == 1 else Look.MUTED, 0, 0, 12)
		sb.border_width_left = 4
		box.add_theme_stylebox_override("panel", sb)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.custom_minimum_size.x = 340
		var v = VBoxContainer.new()
		var head: String = "%s · %s" % [cols[i][1], G.date_label(int(q.week), false)]
		if side_of is Callable and q.has("shift"): head += " · for " + side_of.call(q)
		v.add_child(Look.caps(head, 11, Look.RED if i == 1 else Look.MUTED, 1))
		var t: String = String(q.text).strip_edges()
		var quoted: bool = q.get("spoken", true) or t.begins_with("\"") or t.begins_with("“")
		var told: String = ("“%s”" % t.trim_prefix("\"").trim_suffix("\"").trim_prefix("“").trim_suffix("”")) if quoted else ("Chose to " + t.substr(0, 1).to_lower() + t.substr(1).trim_suffix("."))
		if String(q.get("title", "")) != "": v.add_child(Look.label("On “%s”:" % q.title, "body", 13, Look.MUTED, true))
		v.add_child(Look.label(told, "news_italic", 16, Look.INK, true))
		box.add_child(v)
		h.add_child(box)
		if i == 0: h.add_child(Look.label("→", "display", 22, Look.RED))
	return h
