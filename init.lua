local M = minetest.get_meta
local S = techage.S

local EX_POINTS = tonumber(minetest.settings:get("ta5_machines_expoints")) or 15


local Machines = {
	{"grinder",        "Grinder",        "techage:ta4_grinder_pas", "default:mese_crystal",        8,  18},
	{"gravelsieve",    "Gravel Sieve",   "techage:ta4_gravelsieve_pas", "default:mese_crystal",    8,  10},
	{"electronic_fab", "Electronic Fab", "techage:ta4_electronic_fab_pas", "default:diamond", 1,  24, 2},
	{"autocrafter",    "Autocrafter",    "techage:ta4_autocrafter_pas", "default:diamond",    8,  18},
	{"pusher",         "Pusher",         "techage:ta4_pusher_pas", "techage:iron_ingot",         24},
	{"distributor",    "Distributor",    "techage:ta4_distributor_pas", "techage:iron_ingot",    48},
	{"quarry",         "Quarry",         "techage:ta4_quarry_pas", "default:diamond",         1,  28, 2},
}
local function set_sizes(pos, sizes)
	local inv = M(pos):get_inventory()
	for name, size in pairs(sizes) do
		inv:set_size(name, size)
	end
end

local Init = {
	grinder = function(pos) set_sizes(pos, {src = 9, dst = 9}) end,
	gravelsieve = function(pos) set_sizes(pos, {src = 9, dst = 9}) end,
	quarry = function(pos) set_sizes(pos, {main = 9}) end,
	electronic_fab = function(pos) set_sizes(pos, {src = 8, dst = 8}) end,
	autocrafter = function(pos) set_sizes(pos, {src = 16, recipe = 9, dst = 9, output = 1}) end,
	pusher = function(pos)
		local param2 = minetest.get_node(pos).param2
		M(pos):set_int("pull_dir", techage.side_to_outdir("L", param2))
		M(pos):set_int("push_dir", techage.side_to_outdir("R", param2))
		set_sizes(pos, {main = 1})
	end,
	distributor = function(pos)
		M(pos):set_string("filter", minetest.serialize({false, false, false, false}))
		set_sizes(pos, {src = 8, yellow = 6, green = 6, red = 6, blue = 6})
	end,
}

local FILL = "techage_filling_ta4.png^"
local SIDE = "techage_frame_ta5.png"
local TOP = "techage_frame_ta5_top.png"
local OUTP = FILL .. SIDE .. "^techage_appl_outp.png"
local INP = FILL .. SIDE .. "^techage_appl_inp.png"

local function anim(name, length, size)
	return {
		name = name,
		backface_culling = false,
		animation = {type = "vertical_frames", aspect_w = size or 32, aspect_h = size or 32, length = length},
	}
end

local function standard(top, top_act, front, front_act)
	return {
		pas = {top, FILL .. SIDE, OUTP, INP, front, front},
		act = {top_act, FILL .. SIDE, OUTP, INP, front_act or front, front_act or front},
	}
end

local function appl(name)
	return FILL .. "techage_appl_" .. name .. ".png^" .. SIDE
end

local Tiles = {
	grinder = standard(
		"techage_appl_grinder.png^" .. TOP,
		anim("techage_appl_grinder4.png^techage_frame4_ta5.png", 1.0),
		appl("grinder2")),
	gravelsieve = standard(
		"techage_appl_sieve_top.png^" .. TOP,
		anim("techage_appl_sieve4_top.png^techage_frame4_ta5.png", 2.0),
		appl("sieve")),
	electronic_fab = standard(
		FILL .. TOP, FILL .. TOP,
		appl("electronic_fab"),
		anim("techage_filling4_ta4.png^techage_appl_electronic_fab4.png^techage_frame4_ta5.png", 1.0)),
	autocrafter = standard(
		FILL .. "techage_appl_autocrafter.png^" .. TOP,
		anim("techage_filling4_ta4.png^techage_appl_autocrafter4.png^techage_frame4_ta5.png", 1.0),
		appl("autocrafter"),
		anim("techage_filling4_ta4.png^techage_appl_autocrafter4.png^techage_frame4_ta5.png", 1.0)),
}

local frame14 = "[combine:32x448"
for i = 0, 13 do
	frame14 = frame14 .. ":0," .. (i * 32) .. "=techage_frame_ta5.png"
end

local function reframe(tiles)
	local out = {}
	for i, tile in ipairs(tiles) do
		local t = type(tile) == "table" and table.copy(tile) or {name = tile}
		if t.name:find("techage_frame14_ta4.png", 1, true) then
			t.name = t.name:gsub("techage_frame14_ta4%.png", function() return frame14 end)
		else
			t.name = t.name:gsub("techage_frame(%w-)_ta4(_?%a*)%.png", function(n, suffix)
				if n == "" and suffix == "_top" then
					return TOP
				end
				return "techage_frame" .. n .. "_ta5.png"
			end)
		end
		out[i] = t
	end
	return out
end

local function points_of(player)
	return player and techage.get_expoints(player) or 0
end

local function missing(points)
	return S("Ex-points missing (@1 < @2)", points, EX_POINTS)
end

local function check_player(pos, player)
	local points = points_of(player)
	if points >= EX_POINTS then
		M(pos):set_int("ta5_unlocked", 1)
		return true
	end
	local nvm = techage.get_nvm(pos)
	local state = minetest.registered_nodes[techage.get_node_lvm(pos).name].consumer.State
	nvm.ta_state_tooltip = missing(points)
	M(pos):set_string("formspec", state.formspec_func(state, pos, nvm) or "")
	return false
end

local function guard_start(state)
	local can_start = state.can_start
	state.can_start = function(pos, nvm, old_state)
		if EX_POINTS > 0 and M(pos):get_int("ta5_unlocked") ~= 1 then
			local owner = minetest.get_player_by_name(M(pos):get_string("owner"))
			local points = points_of(owner)
			if points < EX_POINTS then
				return missing(points)
			end
			M(pos):set_int("ta5_unlocked", 1)
		end
		return can_start(pos, nvm, old_state)
	end
end

local function guard(func, player_arg, denied)
	if not func then return end
	return function(...)
		local args = {...}
		local n = select("#", ...)
		local quit = player_arg == 4 and args[3].quit
		if EX_POINTS > 0 and not quit and not check_player(args[1], args[player_arg]) then
			return denied
		end
		return func(unpack(args, 1, n))
	end
end

local LEVELS = {"2", "1", "0", "-1", "-2", "-3", "-5", "-10", "-15", "-20"}
local DEPTHS = {"1", "2", "3", "5", "7", "10", "15", "20", "25", "40", "60", "80", "120", "140"}
local SIZES = {"3x3", "5x5", "7x7", "9x9", "11x11", "13x13"}

local function dropdown(y, name, list, value, default_idx)
	local idx = default_idx
	for i, item in ipairs(list) do
		if item == tostring(value) then idx = i end
	end
	return "dropdown[0," .. y .. ";1.5;" .. name .. ";" .. table.concat(list, ",") .. ";" .. idx .. "]"
end

local function quarry_formspec(self, pos, nvm)
	return "size[8,8]" ..
		default.gui_bg ..
		default.gui_bg_img ..
		default.gui_slots ..
		"box[0,-0.1;7.8,0.5;#c6e8ff]" ..
		"label[3.5,-0.1;" .. minetest.colorize("#000000", S("Quarry")) .. "]" ..
		techage.question_mark_help(8, S("Start level = 0\nmeans the same level\nas the quarry is placed")) ..
		dropdown(0.8, "level", LEVELS, nvm.start_level or 1, 2) ..
		"label[1.6,0.9;" .. S("Start level") .. "]" ..
		dropdown(1.8, "depth", DEPTHS, nvm.quarry_depth or 1, 1) ..
		"label[1.6,1.9;" .. S("Digging depth") .. " (" .. (nvm.level or "-") .. ")]" ..
		dropdown(2.8, "hole_size", SIZES, nvm.hole_size or "5x5", 2) ..
		"label[1.6,2.9;" .. S("Hole size") .. "]" ..
		"list[context;main;5,0.8;3,3;]" ..
		"image[4,0.8;1,1;" .. techage.get_power_image(pos, nvm) .. "]" ..
		"image_button[4,2.8;1,1;" .. self:get_state_button_image(nvm) .. ";state_button;]" ..
		"tooltip[4,2.8;1,1;" .. self:get_state_tooltip(nvm) .. "]" ..
		"list[current_player;main;0,4.3;8,4;]" ..
		"listring[context;main]" ..
		"listring[current_player;main]"
end

local function update_quarry_formspec(pos)
	local state = minetest.registered_nodes[techage.get_node_lvm(pos).name].consumer.State
	M(pos):set_string("formspec", quarry_formspec(state, pos, techage.get_nvm(pos)))
end

local function quarry_callbacks(src)
	local consumer = src.consumer
	local state = consumer.State
	return {
		formspec = quarry_formspec,
		node_timer = function(pos, elapsed)
			consumer.node_timer(pos, elapsed)
			update_quarry_formspec(pos)
		end,
		on_rightclick = function(pos, node, clicker)
			techage.set_activeformspec(pos, clicker)
			update_quarry_formspec(pos)
		end,
		on_receive_fields = function(pos, formname, fields, player)
			if minetest.is_protected(pos, player:get_player_name()) then
				return
			end
			src.on_receive_fields(pos, formname, fields, player)
			local nvm = techage.get_nvm(pos)
			if nvm.hole_size == "13x13" then
				nvm.hole_diameter = 13
			end
			update_quarry_formspec(pos)
		end,
		on_state_change = function(pos, old_state, new_state)
			state.on_state_change(pos, old_state, new_state)
			if new_state == techage.RUNNING then
				local nvm = techage.get_nvm(pos)
				local top = pos.y + (nvm.start_level or 0)
				minetest.emerge_area(
					{x = pos.x - 13, y = top - (nvm.quarry_depth or 1), z = pos.z - 13},
					{x = pos.x + 13, y = top, z = pos.z + 13})
			end
		end,
	}
end

local function register(base, title, source, top_item, num_items, power, cycle_time)
	local src = minetest.registered_nodes[source]
	if not src then
		minetest.log("warning", "[ta5_machines] missing node " .. source)
		return
	end
	local consumer = src.consumer
	local state = consumer.State
	local src_act = minetest.registered_nodes[state.node_name_active]
	local tiles = Tiles[base] or {pas = reframe(src.tiles), act = reframe(src_act.tiles)}

	local def = {
		drawtype = src.drawtype,
		paramtype = src.paramtype,
		node_box = src.node_box,
		selection_box = src.selection_box,
		cycle_time = cycle_time or consumer.cycle_time,
		standby_ticks = state.standby_ticks,
		formspec = state.formspec_func,
		can_start = state.can_start,
		on_state_change = state.on_state_change,
		tubing = techage.NodeDef[source],
		after_place_node = Init[base],
		can_dig = src.can_dig,
		node_timer = consumer.node_timer,
		on_receive_fields = src.on_receive_fields,
		on_rightclick = src.on_rightclick,
		ta_rotate_node = src.ta_rotate_node,
		allow_metadata_inventory_put = guard(src.allow_metadata_inventory_put, 5, 0),
		allow_metadata_inventory_move = guard(src.allow_metadata_inventory_move, 7, 0),
		allow_metadata_inventory_take = src.allow_metadata_inventory_take,
		on_metadata_inventory_move = src.on_metadata_inventory_move,
		on_metadata_inventory_put = src.on_metadata_inventory_put,
		on_metadata_inventory_take = src.on_metadata_inventory_take,
		groups = table.copy(src.groups),
		sounds = src.sounds,
		num_items = {[5] = num_items},
		power_consumption = power and {[5] = power},
		tube_sides = base == "distributor" and {B=1, R=1, F=1, L=1, D=1, U=1}
				or base ~= "autocrafter" and base ~= "pusher" and base ~= "quarry"
				and {L=1, R=1, U=1} or nil,
	}
	if base == "quarry" then
		for k, v in pairs(quarry_callbacks(src)) do
			def[k] = v
		end
	end
	def.on_receive_fields = guard(def.on_receive_fields, 4)

	local _, _, _, name = techage.register_consumer(base, S(title), tiles, def,
		{false, false, false, false, true},  -- TA5 only
		"ta5_machines:ta")

	minetest.registered_nodes[name].consumer.stage = consumer.stage
	local new_state = minetest.registered_nodes[name].consumer.State
	guard_start(new_state)

	if src.ta4_formspec then
		local def = {ta5_formspec = {menu = src.ta4_formspec, ex_points = EX_POINTS}}
		minetest.override_item(name, def)
		minetest.override_item(new_state.node_name_active, def)
	end

	minetest.register_craft({
		output = name,
		recipe = {
			{"", top_item, ""},
			{"", source, ""},
			{"", "techage:ta5_aichip", ""},
		},
	})
end

for _, m in ipairs(Machines) do
	register(unpack(m))
end
