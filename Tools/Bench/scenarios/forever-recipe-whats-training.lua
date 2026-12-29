-- Forever: recipe places from What's Training? when it's installed, else
-- Goldsmith's own (user, 2026-12-27), and Forever's skill numbers
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end
C_Map.GetMapPosFromWorldPos = function(_, _, uiMapID) return uiMapID or 1414, CreateVector2D(0.5, 0.5) end
C_Map.GetMapInfoAtPosition = function() return { mapID = 1446, name = "Tanaris" } end
C_Map.GetAreaInfo = function(a) return ({ [618] = "Winterspring", [33] = "Stranglethorn Vale", [12] = "Elwynn Forest", [616] = "Mount Hyjal" })[a] end
C_Map.GetWorldPosFromMapPos = function(map) return map == 1434 and 0 or 1, CreateVector2D(map, 0) end
UnitPosition = function() return 1434, 5, 0, 0 end
local pinned
C_Map.SetUserWaypoint = function(point) pinned = point end
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end }
UnitFactionGroup = function() return "Horde" end
local addon = bench.Login("Mysticmead", { db = db })
local function Tip()
    local t = { lines = {} }
    function t:AddLine(text) table.insert(self.lines, text or "") end
    function t:AddDoubleLine(l, r) table.insert(self.lines, (l or "") .. " | " .. (r or "")) end
    return t
end
GoldsmithRecipeData = {
    recipes = { [990001] = { items = { 1 } }, [990005] = { items = { 1 } } },
    items = { [1] = { name = "Pattern: Bench", rank = 275, price = 16000, vendors = { { 11189 } } } },
    npcs = { [11189] = { "Oldname", "", 40, 40, 1, 100, 200 } }, quests = {},
    colors = { [990001] = { 290, 320 }, [990005] = { 290, 320 } }, skill = { [990001] = 230, [1290001] = 40, [1290009] = 300 },
    extra = { [1290009] = { vendor = { name = "Aisarra", area = 616, map = 2482, x = 0.71, y = 0.51 }, need = "Bench reputation" } } }
local loads = {}
C_AddOns.LoadAddOn = function(name)
    table.insert(loads, name)
    if name ~= "WhatsTraining_RecipeSources" then return end
    WhatsTraining_RecipeSourcesData = { itemNames = {}, sources = {
        { kind = "npc", id = 11189, name = "Qia", places = { { area = 618, map = 1452, pins = { 61.2, 37.2 } } } },
        { kind = "npc", id = 2, name = "Allie", side = "Alliance", places = { { area = 12, map = 1429, pins = { 1, 2 } } } },
        { kind = "npc", id = 3, name = "Far", side = "Horde", places = { { area = 618, map = 1452, pins = { 1, 2 } } } },
        { kind = "npc", id = 4, name = "Near", side = "Horde", places = { { area = 33, map = 1434, pins = { 31.7, 28.9 } } } },
        { kind = "npc", id = 5, name = "Ogre", places = { { area = 33, map = 1434, cells = { 1 }, areaWaypoints = { 0.3, 0.5 } } } },
        { kind = "npc", id = 6, name = "Nomap", places = { { area = 618 } } },
        { kind = "npc", id = 9499, name = "Plugger", places = { { area = 1585 } } },
    }, recipes = {
        [990001] = { vendors = { 1 } }, [1290001] = { trainers = { 2, 3, 4 } }, [1290002] = { trainers = { 2 } },
        [1290003] = { drops = { { category = "world", levels = { 5, 14 } }, { category = "zone", area = 33, method = "fishing" } } },
        [1290006] = { vendors = { 7 } },
        [1290004] = { drops = { { category = "specific", sources = { 5, 6 } } } },
        [1290005] = { quests = { { name = "Potion", level = 10, alternatives = {
            { sides = { "Alliance" }, starts = { 2 } }, { sides = { "Horde" }, starts = { 4 } } } } } },
    } }
end
local function Say(id) local t = Tip() addon:RecipeWhereToLearn(t, { recipeID = id }, false) return t.lines end
local t = Say(990001)
bench.Has("its place, our price", t, "Vendor: Qia, Winterspring 61, 37 | 1g 60s", true)
GoldsmithRecipeData.items[1].vendors[1][2] = 1
bench.Has("limited stock: says so", Say(990001), "1g 60s · limited stock", true)
bench.Equal("on the row too", addon:RecipeSourceShort({ recipeID = 990001 }), "vendor in Winterspring · limited")
GoldsmithRecipeData.items[1].vendors[1][2] = nil
bench.Has("says where from", t, "From What's Training.", true)
t = Say(1290001)
bench.Has("a new recipe, nearest trainer first", { t[2] }, "Trainer: Near, Stranglethorn Vale 32, 29", true)
bench.HasNot("not the other side's", t, "Allie", true)
bench.HasNot("no price known isn't free", t, "free", true)
bench.Has("only theirs", Say(1290002), "Only the other faction can get it.", true)
t = Say(1290003)
bench.Has("world drop", t, "World drop, from mobs level 5-14", true)
bench.Has("fishing", t, "Fishing: Stranglethorn Vale", true)
t = Say(1290004)
bench.Has("mob", t, "Drop: Ogre, Stranglethorn Vale 30, 50", true)
bench.Has("no map", t, "Drop: Nomap, Winterspring", true)
-- An area the game has no name for (user's screen, 2026-12-28)
GetRealZoneText = function(map) return map == 230 and "Blackrock Depths" or "" end
bench.Equal("in a dungeon", addon:RecipeSourceShort({ recipeID = 1290006 }), "vendor in Blackrock Depths")
bench.Has("on the hover too", Say(1290006), "Vendor: Plugger, Blackrock Depths", true)
GetRealZoneText = function() return "" end
bench.Equal("no name at all: no question mark", addon:RecipeSourceShort({ recipeID = 1290006 }), "vendor in a dungeon")
-- Bind on pickup or not (user, 2026-12-28)
GoldsmithRecipeData.bop, GoldsmithRecipeData.teach = { [990001] = 1 }, { [990005] = 2 }
bench.Equal("binds on pickup", addon:RecipeBinds({ recipeID = 990001 }), true)
bench.Equal("not bound", addon:RecipeBinds({ recipeID = 990005 }), false)
bench.Equal("no item teaches it: says nothing", addon:RecipeBinds({ recipeID = 1290001 }), nil)
bench.Has("your side's quest", Say(1290005), "Quest: Potion, from Near, Stranglethorn Vale 32, 29 | level 10", true)
bench.Equal("after the name", addon:RecipeSourceShort({ recipeID = 1290001 }), "trainer in Stranglethorn Vale")
bench.Check("pins it", addon:PinRecipe({ recipeID = 990001 }) and pinned.m == 1452 and math.abs(pinned.x - 0.612) < 0.001)
bench.Has("not in What's Training: Goldsmith's own", Say(990005), "Vendor: Oldname, Tanaris", true)
local function Need(r) local text, _, sure = addon:SkillNeeded({ unlearned = true, recipe = r }) return (text or "none") .. (sure and " sure" or "") end
bench.Equal("Forever's skill", Need({ recipeID = 990001, grayLevel = 275 }), "230 sure")
bench.Equal("grey as vanilla: vanilla's", Need({ recipeID = 990005, grayLevel = 320 }), "275 sure")
bench.Equal("grey moved: no guess", Need({ recipeID = 990005, grayLevel = 275 }), "none")
bench.Equal("no data on it: no guess", Need({ recipeID = 1290010, grayLevel = 330 }), "none")
bench.Equal("left out of Not learned yet", #addon:KeepWorthLearning({ { unlearned = true, charKey = addon.charKey, info = { profit = 5 }, recipe = { recipeID = 1290010, grayLevel = 330, profession = "Cooking" } } }), 0)
bench.Equal("checked by hand", Need({ recipeID = 1290009, grayLevel = 330 }), "300 sure")
t = Say(1290009)
bench.Has("its vendor", t, "Vendor: Aisarra, Mount Hyjal 71, 51", true)
bench.Has("what unlocks it", t, "Needs: Bench reputation", true)
bench.HasNot("not called vanilla", t, "vanilla", true)
bench.Has("nobody knows", Say(1290010), "Nobody has recorded where yet.", true)
bench.Equal("each asked for once", #loads, 1)
bench.Done()
