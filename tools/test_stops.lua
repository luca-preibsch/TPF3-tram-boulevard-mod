-- Offline test for luca_tram_stops stops.script.lua (run via: node tools/test_stops.js)
-- Stubs the game helpers, runs every option combination and checks indices and node joins.
local SCRIPT = ...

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
			for _, seg in ipairs(data) do entries[#entries + 1] = seg[1]; entries[#entries + 1] = seg[#seg] end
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
	for _, t in ipairs(sub.station.terminals) do
		local vl = sub.laneLists[t.vehicleNode[1] + 1]
		if not vl then errs[#errs + 1] = "vehicle lane missing" else
			local n = #laneNodes(vl)
			if t.vehicleNode[2] < 0 or t.vehicleNode[2] >= n then errs[#errs + 1] = "vehicleNode out of range" end
		end
		for _, pe in ipairs(t.personEdges) do
			local pl = sub.laneLists[pe[1] + 1]
			if not pl or pe[2] < 0 or pe[2] >= #pl.segs then errs[#errs + 1] = "personEdge out of range " .. pe[2] end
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
			if isPerson then
				if joined then personJoins = personJoins + 1 end
			elseif not joined then
				errs[#errs + 1] = string.format("vehicle lane %d end (%.1f, %.1f) joins nothing", i - 1, pt[1], pt[2])
			end
		end
		-- a walkway may be a dead end (platform), but it must be reachable from at least one end
		if isPerson and personJoins == 0 then errs[#errs + 1] = string.format("walkway %d is unreachable", i - 1) end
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

for size = 1, 3 do for pass = 1, 2 do for bus = 1, 2 do for stops = 1, 2 do for rev = 1, 4 do for cross = 1, 2 do
	local label = string.format("island size=%d pass=%d bus=%d stops=%d rev=%d cross=%d", size, pass, bus, stops, rev, cross)
	run(label, fns.islandFn, { lts_size = size, lts_pass = pass, lts_bus = bus, lts_stops = stops, lts_length = 2,
		lts_reverse = rev, lts_crossing = cross, lts_fence = 1, year = 1985 })
end end end end end end
for len = 1, 4 do run("island length=" .. len, fns.islandFn, { lts_length = len, year = 1930 }) end
for conn = 1, 3 do for st = 1, 3 do for len = 1, 4 do
	run(string.format("terminal conn=%d stops=%d len=%d", conn, st + 1, len), fns.terminalFn,
		{ lts_conn = conn, lts_tstops = st, lts_length = len, year = 1960 })
end end end
for s = 1, 2 do for cross = 1, 2 do
	run(string.format("side size=%d cross=%d", s, cross), fns.sideFn, { lts_side_size = s, lts_length = 2, lts_crossing = cross, year = 2000 })
end end
run("island defaults (no params)", fns.islandFn, {})
run("terminal defaults", fns.terminalFn, {})
run("side defaults", fns.sideFn, {})
print(string.format("\n%d combinations, %d failed", total, failed))
