-- Probe island stop: updateFn
-- Local frame: x = along the road (build direction of the stubs), y = left of x, z = up.
-- Direction A travels +x on the right half (y < 0), direction B travels -x on the left half (y > 0).
-- Each platform sits right of its tram lane in the direction of travel (outside the tram lanes).
local transf = require "::/scripts/mat4.tl"
local vec3 = require "::/scripts/vec3.tl"
local laneutil = require "::/scripts/construction/laneutil.lua"
local constructionutil = require "::/scripts/construction/constructionutil.lua"

local STUB_TEMPLATES = {
	"tram_boulevard::/infrastructure/street/tram_boulevard/probe_a.street_template",
	"tram_boulevard::/infrastructure/street/tram_boulevard/probe_b.street_template",
	"tram_boulevard::/infrastructure/street/tram_boulevard/probe_c.street_template",
}
local LENGTHS = { 30, 45, 60, 75 }
local STUB = 10           -- length of each boulevard stub (m)

-- Lane path positions across the road (must match the street template lane centres)
local Y_TRAM = 1.75       -- tram/bus lane centre
local Y_PLATFORM = 5.0    -- platform (former buffer strip) centre
local Y_CAR_IN = 8.25
local Y_CAR_OUT = 11.75
local Y_SIDEWALK = 15.35  -- sidewalk path (lane centre 15.5, vanilla offset 0.15)

local VEHICLE_SPEED = 50
local PERSON_SPEED = 2
local MODES_CAR = { "CAR", "BUS", "TRUCK" }
local MODES_TRAMBUS = { "BUS", "TRAM", "ELECTRIC_TRAM" }

local function p(x, y) return { x, y, 0 } end

-- polyline through the given x values at height y -> list of straight segments
local function line(xs, y)
	local segs = {}
	for i = 1, #xs - 1 do
		segs[#segs + 1] = { p(xs[i], y), p(xs[i + 1], y) }
	end
	return segs
end

local function vehicleLane(xs, y, modes)
	local lane = laneutil.createLane(line(xs, y), modes, VEHICLE_SPEED, 3, false)
	lane.forwardOnly = true
	return lane
end

function data()
return {
	updateFn = function(captureParams, params)
		local stubIndex = params.tb_stub or 1
		local length = LENGTHS[params.tb_length or 2] or 45
		local h = length / 2
		local x0 = -h + 3 -- crosswalk position (start end)

		print(string.format("[TramBoulevard] probe stop update: stub=%d length=%d", stubIndex, length))

		local result = {}
		result.subconstructions = {}

		-- Boulevard stubs: node 0 = west outer end, 1 = west inner, 2 = east inner, 3 = east outer
		constructionutil.addEdges(
			{ { p(-h - STUB, 0), p(-h, 0) }, { p(h, 0), p(h + STUB, 0) } },
			result, "STREET",
			{ type = STUB_TEMPLATES[stubIndex] or STUB_TEMPLATES[1], tramTrackType = "ELECTRIC" },
			false, { 0, 3 }, { 0, 3 })

		local sub = { laneLists = {}, models = {} }
		local L = sub.laneLists
		local function add(lane) L[#L + 1] = lane; return #L - 1 end -- 0-based index

		-- Direction A (+x), right half
		add(vehicleLane({ -h, h }, -Y_CAR_OUT, MODES_CAR))
		add(vehicleLane({ -h, h }, -Y_CAR_IN, MODES_CAR))
		local tramA = add(vehicleLane({ -h, 0, h }, -Y_TRAM, MODES_TRAMBUS))
		-- Direction B (-x), left half
		add(vehicleLane({ h, -h }, Y_CAR_OUT, MODES_CAR))
		add(vehicleLane({ h, -h }, Y_CAR_IN, MODES_CAR))
		local tramB = add(vehicleLane({ h, 0, -h }, Y_TRAM, MODES_TRAMBUS))

		-- Sidewalks (split at the crosswalk so the crosswalk connects)
		add(laneutil.createLane(line({ -h, x0, h }, -Y_SIDEWALK), { "PERSON" }, PERSON_SPEED, 2, true))
		add(laneutil.createLane(line({ -h, x0, h }, Y_SIDEWALK), { "PERSON" }, PERSON_SPEED, 2, true))

		-- Platforms: nodes 0..3 = start, crosswalk, middle, end
		local platformA = add(laneutil.createLane(line({ -h + 1, x0, 0, h - 1 }, -Y_PLATFORM), { "PERSON" }, PERSON_SPEED, 2, false))
		local platformB = add(laneutil.createLane(line({ -h + 1, x0, 0, h - 1 }, Y_PLATFORM), { "PERSON" }, PERSON_SPEED, 2, false))

		-- Crosswalk: sidewalk A -> platform A -> platform B -> sidewalk B
		add(laneutil.createLane({
			{ p(x0, -Y_SIDEWALK), p(x0, -Y_PLATFORM) },
			{ p(x0, -Y_PLATFORM), p(x0, Y_PLATFORM) },
			{ p(x0, Y_PLATFORM), p(x0, Y_SIDEWALK) },
		}, { "PERSON" }, PERSON_SPEED, 2, false))

		-- Shelter markers (vanilla model, reused by reference) to show platform position/orientation
		sub.models[#sub.models + 1] = { id = "::/stations/street/small_stops/small_new.mdl", transf = transf.transl(vec3.new(0, -Y_PLATFORM, 0)) }
		sub.models[#sub.models + 1] = { id = "::/stations/street/small_stops/small_new.mdl", transf = transf.mul(transf.transl(vec3.new(0, Y_PLATFORM, 0)), transf.rotZ(math.pi)) }

		local function terminal(platform, tram, tag)
			return {
				tag = tag,
				personEdges = { { platform, 0 }, { platform, 1 }, { platform, 2 } },
				personNodes = { { platform, 0 }, { platform, 1 }, { platform, 2 } },
				vehicleNode = { tram, 1 }, -- middle of the platform
				transportModes = MODES_TRAMBUS,
				passengers = true,
				cargo = false,
			}
		end

		sub.station = {
			tag = 1,
			terminals = { terminal(platformA, tramA, 1), terminal(platformB, tramB, 2) },
			pool = { edges = {}, capacity = 0 },
			catchmentAreas = { { position = { 0, 0, 0 }, radius = 200 } },
		}
		constructionutil.addStationCapacities(sub)

		result.subconstructions[1] = sub

		result.snapPoint = {
			transf = transf.transl(vec3.new(-h - STUB, 0, 0)),
			snapToBaseEdgeTypes = { "STREET" },
			allowSnapToBaseEdgeEnds = true,
		}

		result.cost = 60000
		result.maintenanceCost = 10000
		return result
	end
}
end
