-- Forever: a material is only made on a character of your own faction, since
-- Alliance and Horde can't mail each other (user, 2026-12-10)
local h = assert(io.open(BENCH_DIR .. "../../Planner.lua", "rb"))
local source = h:read("*a"):gsub("\r", "")
h:close()
local bench = dofile(BENCH_DIR .. "bench.lua")
local ALT, RECIPE = "Bench Alt-Bench", 990900
local chars = { ["Me-Bench"] = { professions = {} },
    [ALT] = { professions = { Jewelcrafting = {} }, knownRecipes = { [RECIPE] = true }, faction = "Horde" } }
local a = source:find("local function SalvagerElsewhere", 1, true)
local b = select(2, source:find("table.sort(knowers)\n    return knowers[1]\nend\n", a, true))
local side = true
local stub = { charKey = "Me-Bench", StatsChar = function() return nil end, UsingTourData = function() return false end,
    KnowsRecipe = function() return false end, IsCharacterIncluded = function() return true end,
    GetCrafter = function() return nil end, SameSide = function(_, key) return key ~= ALT or side end }
local env = setmetatable({ addon = stub, GoldsmithDB = { characters = chars }, KeyOf = function() return "Me-Bench" end }, { __index = _G })
local chunk = assert(loadstring(source:sub(a, b) .. "\nreturn SalvagerElsewhere, MakerElsewhere"))
setfenv(chunk, env)
local salvager, maker = chunk()
bench.Equal("your side: makes it", maker(RECIPE), ALT)
bench.Equal("your side: salvages it", salvager("Jewelcrafting"), ALT)
side = false
bench.Check("the other side: doesn't make it", not maker(RECIPE))
bench.Check("the other side: doesn't salvage it", not salvager("Jewelcrafting"))
bench.Done()
