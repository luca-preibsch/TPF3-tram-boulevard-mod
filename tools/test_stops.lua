-- Offline test for luca_tram_stops stops.script.lua (run via: node tools/test_stops.js)
-- Stubs the game helpers, runs every option combination and checks indices and node joins.
local SCRIPT = ...
USED = {} -- every street template and model referenced (checked by tools/check_resources.py)

local function vnew(x, y, z) return { x = x, y = y, z = z } end
local stubs = {
	["::/scripts/mat4.tl"] = setmetatable({}, { __index = function() return function() return {} end end }),
	["::/scripts/vec3.tl"] = { new = vnew },
	["::/scripts/construction/laneutil.lua"] = {
		createLane = function(data, modes, speed, width, linkable)
			assert(type(modes) == "table" and #modes > 0, "lane without modes")
			for _, seg in ipairs(data) do assert(#seg == 2 or #seg == 4, "bad segment point count " .. #seg) end
			return { segs = data, transportModes = modes, speedLimit = speed, linkable = linkable }
		end,
	},
	["::/scripts/construction/constructionutil.lua"] = {
		addEdges = function(data, result, typ, params, free, snap, freeNodes)
			result.edgeLists = result.edgeLists or {}
			local entries = {}
			for _, seg in ipairs(data) do
				entries[#entries + 1] = seg[1]; entries[#entries + 1] = seg[#seg]
				local a, b = seg[1], seg[#seg]
				local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
				-- the game refused a stop with a 3 m section edge ("Bau nicht moeglich"); 10 m end pieces built
				-- fine (user test 2026-12-18): keep every edge >= 10 m
				if len < 9.9 then error(string.format("edge only %.1f m long (min 10 m)", len)) end
			end
			USED[params.type] = true
			for _, i in ipairs(snap or {}) do assert(entries[i + 1], "snap node out of range " .. i) end
			result.edgeLists[#result.edgeLists + 1] = { params = params, entries = entries, snapNodes = snap }
		end,
		addStationCapacities = function() end,
	},
}
require = function(name) return assert(stubs[name], "unexpected require " .. tostring(name)) end

local function same(a, b) return math.abs(a[1] - b[1]) < 0.01 and math.abs(a[2] - b[2]) < 0.01 and math.abs((a[3] or 0) - (b[3] or 0)) < 0.01 end

-- unique nodes of a lane in order (segment ends)
local function laneNodes(lane)
	local nodes = {}
	for _, seg in ipairs(lane.segs) do
		for _, pt in ipairs({ seg[1], seg[#seg] }) do
			if #nodes == 0 or not same(nodes[#nodes], pt) then nodes[#nodes + 1] = pt end
		end
	end
	return nodes
end

local function onEdgeNode(result, pt)
	for _, list in ipairs(result.edgeLists) do
		for _, e in ipairs(list.entries) do if math.abs(e[1] - pt[1]) < 0.01 and math.abs(e[2]) < 0.01 then return true end end
	end
	return false
end

local function anyLaneNode(sub, pt, except)
	for i, lane in ipairs(sub.laneLists) do
		if i ~= except then
			for _, n in ipairs(laneNodes(lane)) do if same(n, pt) then return true end end
		end
	end
	return false
end

local chunk = assert(loadfile(SCRIPT))
chunk()
local fns = data()

local function check(name, fn, params)
	local ok, res = pcall(fn, {}, params)
	if not ok then return false, "ERROR " .. tostring(res) end
	local sub = res.subconstructions[1]
	local errs = {}
	for _, list in ipairs(res.edgeLists or {}) do if list.params and list.params.type then USED[list.params.type] = true end end
	for _, t in ipairs(sub.station.terminals) do
		for _, m in ipairs(sub.models) do USED[m.id] = true end
		local vl = sub.laneLists[t.vehicleNode[1] + 1]
		if t.vehicleNode[1] == -1 then
			-- rail-station style: node index counted over all edge lists
			local total = 0
			for _, list in ipairs(res.edgeLists) do total = total + #list.entries end
			if t.vehicleNode[2] < 0 or t.vehicleNode[2] >= total then errs[#errs + 1] = "edge vehicleNode out of range" end
		elseif not vl then errs[#errs + 1] = "vehicle lane missing" else
			local n = #laneNodes(vl)
			if t.vehicleNode[2] < 0 or t.vehicleNode[2] >= n then errs[#errs + 1] = "vehicleNode out of range" end
		end
		for _, pe in ipairs(t.personEdges) do
			local pl = sub.laneLists[pe[1] + 1]
			if not pl or pe[2] < 0 or pe[2] >= #pl.segs then errs[#errs + 1] = "personEdge out of range " .. pe[2] end
		end
	end
	-- vehicle lanes: no very short pieces (a 1 m piece between the stop's joint and the second-track
	-- switch crashed the game's routing: "AppendUntilEndOfStation" assertion, user test 2026-12-18)
	for i, lane in ipairs(sub.laneLists) do
		if lane.transportModes[1] ~= "PERSON" then
			for _, seg in ipairs(lane.segs) do
				local a, b = seg[1], seg[#seg]
				local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
				if len < 2.9 then errs[#errs + 1] = string.format("vehicle lane %d has a %.1f m piece", i - 1, len) end
			end
		end
	end
	-- every lane end must join something: an edge node (vehicle lanes at y=+-path), another lane, or be linkable
	for i, lane in ipairs(sub.laneLists) do
		local nodes = laneNodes(lane)
		local isPerson = lane.transportModes[1] == "PERSON"
		local personJoins = 0
		for _, pt in ipairs({ nodes[1], nodes[#nodes] }) do
			local joined = anyLaneNode(sub, pt, i)
			if not isPerson and not joined then
				-- vehicle lane end: must be at an edge node x
				joined = false
				for _, list in ipairs(res.edgeLists) do
					for _, e in ipairs(list.entries) do if math.abs(e[1] - pt[1]) < 0.01 then joined = true end end
				end
			end
			if isPerson and lane.linkable then joined = true end
			-- rail-like bidirectional lanes may end in a dead end (trams reverse there)
			if not joined and not isPerson and lane.needsReservation and not lane.forwardOnly then joined = true end
			if isPerson then
				if joined then personJoins = personJoins + 1 end
			elseif not joined then
				errs[#errs + 1] = string.format("vehicle lane %d end (%.1f, %.1f) joins nothing", i - 1, pt[1], pt[2])
			end
		end
		-- a walkway may be a dead end (platform), but it must be reachable: an end or any node shared with another lane
		if isPerson and personJoins == 0 then
			for _, pt in ipairs(nodes) do if anyLaneNode(sub, pt, i) then personJoins = 1 end end
		end
		if isPerson and personJoins == 0 then errs[#errs + 1] = string.format("walkway %d is unreachable", i - 1) end
	end
	-- pedestrians: island stops need a LINKABLE walkway end within 3 m of an edge node (pattern of the
	-- working Tram Boulevard station); a linkable end far from any joint was never linked (user tests)
	if fn == fns.islandFn or fn == fns.islandTramFn then
		local inner = {}
		for _, list in ipairs(res.edgeLists) do
			local snaps = {}
			for _, i in ipairs(list.snapNodes or {}) do snaps[i + 1] = true end
			for i, e in ipairs(list.entries) do if not snaps[i] then inner[#inner + 1] = e[1] end end
		end
		local joined = false
		for _, lane in ipairs(sub.laneLists) do
			if lane.transportModes[1] == "PERSON" and lane.linkable then
				local nodes = laneNodes(lane)
				for _, pt in ipairs({ nodes[1], nodes[#nodes] }) do
					for _, list in ipairs(res.edgeLists) do
						for _, e in ipairs(list.entries) do
							if math.abs(pt[1] - e[1]) <= 3.0 then joined = true end
						end
					end
				end
			end
		end
		if not joined then errs[#errs + 1] = "no linkable walkway end near a street joint" end
	end
	return #errs == 0, string.format("%d edge lists, %d lanes, %d terminals, %d models, cost %d%s",
		#res.edgeLists, #sub.laneLists, #sub.station.terminals, #sub.models, res.cost,
		#errs > 0 and ("  PROBLEMS: " .. table.concat(errs, "; ")) or "")
end

local total, failed = 0, 0
local function run(label, fn, params)
	total = total + 1
	local ok, msg = check(label, fn, params)
	if not ok then failed = failed + 1 end
	print((ok and "ok   " or "FAIL ") .. label .. ": " .. msg)
end

for cars = 1, 4 do for tracks = 1, 2 do for bus = 1, 2 do for elec = 1, 2 do for len = 1, 4 do
	run(string.format("island cars=%d tracks=%d bus=%d elec=%d len=%d", cars - 1, tracks, bus, elec, len), fns.islandFn,
		{ lts_cars = cars, lts_tracks = tracks, lts_bus = bus, lts_elec = elec, lts_length = len, year = 1985 })
end end end end end
for tracks = 1, 2 do for rev = 1, 4 do for elec = 1, 2 do for len = 1, 4 do
	run(string.format("island-tram tracks=%d rev=%d elec=%d len=%d", tracks, rev, elec, len), fns.islandTramFn,
		{ lts_tracks = tracks, lts_reverse = rev, lts_elec = elec, lts_length = len, year = 1960 })
end end end end
-- switch-free 2 tracks (lts_ntracks 2, test 2026-12-20); buses only falls back to 1 track
for cars = 1, 4 do for bus = 1, 3 do for elec = 1, 2 do for len = 1, 4 do
	run(string.format("island 2s cars=%d bus=%d elec=%d len=%d", cars - 1, bus, elec, len), fns.islandFn,
		{ lts_cars = cars, lts_ntracks = 2, lts_bus = bus, lts_elec = elec, lts_length = len, year = 1985 })
end end end end
do -- no switch: every vehicle lane of a switch-free 2-track stop is a straight line along x
	local res = fns.islandFn({}, { lts_cars = 3, lts_ntracks = 2, lts_bus = 1, lts_length = 2 })
	local sub, bad, t = res.subconstructions[1], false, 0
	for _, lane in ipairs(sub.laneLists) do
		if lane.transportModes[1] ~= "PERSON" then
			for _, seg in ipairs(lane.segs) do if math.abs(seg[1][2] - seg[#seg][2]) > 1e-6 then bad = true end end
		end
	end
	t = #sub.station.terminals
	total = total + 1; if bad or t ~= 4 then failed = failed + 1 end
	print(((bad or t ~= 4) and "FAIL " or "ok   ") .. "island 2s: no switches, 4 terminals (" .. t .. ")")
end
for _, year in ipairs({ 1900, 1930, 1960, 2010 }) do run("island year=" .. year, fns.islandFn, { year = year }) end
for st = 1, 3 do for elec = 1, 2 do for len = 1, 4 do
	run(string.format("terminal tracks=%d elec=%d len=%d", st + 1, elec, len), fns.terminalFn, { lts_tstops = st, lts_elec = elec, lts_length = len, year = 1960 })
end end end
for ht = 1, 4 do for elec = 1, 2 do for len = 1, 4 do
	run(string.format("head tracks=%d elec=%d len=%d", ht, elec, len), fns.headFn, { lts_htracks = ht, lts_elec = elec, lts_length = len, year = 1990 })
end end end
run("island-tram defaults", fns.islandTramFn, {})
run("head defaults", fns.headFn, {})
run("island defaults (no params)", fns.islandFn, {})
run("terminal defaults", fns.terminalFn, {})
-- bus-only mode ("Vehicles: Buses only" = lts_bus 3): no lane or terminal may carry a tram mode
for cars = 1, 4 do for elec = 1, 2 do for len = 1, 4 do
	local label = string.format("island busonly cars=%d elec=%d len=%d", cars - 1, elec, len)
	local params = { lts_cars = cars, lts_bus = 3, lts_elec = elec, lts_length = len, year = 1985 }
	run(label, fns.islandFn, params)
	local res = fns.islandFn({}, params)
	local bad = false
	for _, lane in ipairs(res.subconstructions[1].laneLists) do
		for _, m in ipairs(lane.transportModes) do if m:find("TRAM") then bad = true end end
	end
	for _, term in ipairs(res.subconstructions[1].station.terminals) do
		for _, m in ipairs(term.transportModes) do if m:find("TRAM") then bad = true end end
	end
	total = total + 1
	if bad then failed = failed + 1 end
	print((bad and "FAIL " or "ok   ") .. label .. ": no tram modes")
end end end
-- tram tool: the stop must react, keep its tracks on removal and take over the catenary choice
local function up(cfg, elec) return fns.upgradeFn({}, { lts_elec = elec }, 0, cfg).lts_elec end
local toolCases = {
	{ "tool remove tracks keeps stop", fns.isAffectedByToolFn({}, {}, { tramTrack = 1 }, {}) == true and up({ tramTrack = 1 }, 1) == 1 },
	{ "tool electric track", up({ tramTrack = 3 }, 2) == 1 },
	{ "tool track without catenary", up({ tramTrack = 2 }, 1) == 2 },
	{ "tool tram-only catenary on/off", up({ tramCatenary = 2 }, 2) == 1 and up({ tramCatenary = 1 }, 1) == 2 },
	-- never "not affected" while hovered by the tram tool: the game then edits our edges itself and crashes
	{ "tool affects bus-only stops (crash guard)", fns.isAffectedByToolFn({}, { lts_bus = 3 }, { tramTrack = 3 }, {}) == true
		and fns.isAffectedByToolFn({}, { lts_bus = 1 }, { tramTrack = 3 }, {}) == true
		and fns.isAffectedByToolFn({}, { lts_bus = 2 }, { tramTrack = 1 }, {}) == true },
	{ "tool changes nothing on bus-only stops", fns.upgradeFn({}, { lts_bus = 3, lts_elec = 1 }, 0, { tramTrack = 2 }).lts_elec == 1
		and fns.upgradeFn({}, { lts_bus = 3, lts_elec = 2 }, 0, { tramTrack = 3 }).lts_elec == 2
		and fns.upgradeFn({}, { lts_bus = 1, lts_elec = 1 }, 0, { tramTrack = 2 }).lts_elec == 2 },
	{ "tool bus lane ignored", fns.isAffectedByToolFn({}, {}, { busLane = true }, {}) == false },
}
for _, c in ipairs(toolCases) do
	total = total + 1
	if not c[2] then failed = failed + 1 end
	print((c[2] and "ok   " or "FAIL ") .. c[1])
end
-- left-hand traffic: the same stops mirrored (only those with rail-like lanes are mirrored by us)
LTS_FORCE_LHT = true
for tracks = 1, 2 do for rev = 1, 4 do for elec = 1, 2 do for len = 1, 4 do
	run(string.format("LHT island-tram tracks=%d rev=%d elec=%d len=%d", tracks, rev, elec, len), fns.islandTramFn,
		{ lts_tracks = tracks, lts_reverse = rev, lts_elec = elec, lts_length = len, year = 1960 })
end end end end
for ht = 1, 4 do for elec = 1, 2 do for len = 1, 4 do
	run(string.format("LHT head tracks=%d elec=%d len=%d", ht, elec, len), fns.headFn, { lts_htracks = ht, lts_elec = elec, lts_length = len, year = 1990 })
end end end
for cars = 1, 4 do for bus = 1, 2 do for elec = 1, 2 do
	run(string.format("LHT island cars=%d bus=%d elec=%d", cars - 1, bus, elec), fns.islandFn, { lts_cars = cars, lts_bus = bus, lts_elec = elec, year = 1985 })
end end end
LTS_FORCE_LHT = nil
local used = {}
for k in pairs(USED) do used[#used + 1] = k end
table.sort(used)
for _, k in ipairs(used) do print("USES " .. k) end
print(string.format("\n%d combinations, %d failed", total, failed))
