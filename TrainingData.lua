local _, ns = ...

-- WoW Forever only. Indexed by the current cap, not the earliest trainable
-- skill. Rank and faction checks: https://www.wow-professions.com/forever/
-- (each profession's -trainers page) and
-- https://wowforeverclasses.com/articles/expert-artisan-trainers-wow-forever
-- Coordinates and localized names adapted from What's Training? Recipe
-- Sources (Camelot). Place names follow the Forever 1.60.1 client.
--[[
MIT License

Copyright (c) 2019

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]

local A, H, BOTH = "Alliance", "Horde", nil

-- Localized names fall back to English when the client uses the same name.
local zones = {
    [1411] = "Durotar",
    [1412] = "Mulgore",
    [1413] = { enUS = "The Barrens", deDE = "Das Brachland", frFR = "Les Tarides", esES = "Los Baldíos" },
    [1416] = { enUS = "Alterac Mountains", deDE = "Alteracgebirge", frFR = "Montagnes d'Alterac", esES = "Montañas de Alterac" },
    [1417] = { enUS = "Arathi Highlands", deDE = "Arathihochland", frFR = "Hautes-terres d'Arathi", esES = "Tierras Altas de Arathi" },
    [1420] = { enUS = "Tirisfal Glades", deDE = "Tirisfal", frFR = "Clairières de Tirisfal", esES = "Claros de Tirisfal" },
    [1421] = { enUS = "Silverpine Forest", deDE = "Silberwald", frFR = "Forêt des Pins argentés", esES = "Bosque de Argénteos" },
    [1424] = { enUS = "Hillsbrad Foothills", deDE = "Vorgebirge von Hillsbrad", frFR = "Contreforts de Hautebrande", esES = "Laderas de Trabalomas" },
    [1425] = { enUS = "The Hinterlands", deDE = "Hinterland", frFR = "Les Hinterlands", esES = "Tierras del Interior" },
    [1426] = "Dun Morogh",
    [1429] = { enUS = "Elwynn Forest", deDE = "Wald von Elwynn", frFR = "Forêt d'Elwynn", esES = "Bosque de Elwynn" },
    [1431] = { enUS = "Duskwood", deDE = "Dämmerwald", frFR = "Bois de la Pénombre", esES = "Bosque del Ocaso" },
    [1432] = "Loch Modan",
    [1433] = { enUS = "Redridge Mountains", deDE = "Rotkammgebirge", frFR = "Les Carmines", esES = "Montañas Crestagrana" },
    [1434] = { enUS = "Stranglethorn Vale", deDE = "Schlingendorntal", frFR = "Vallée de Strangleronce", esES = "Vega de Tuercespina" },
    [1435] = { enUS = "Swamp of Sorrows", deDE = "Sümpfe des Elends", frFR = "Marais des Chagrins", esES = "Pantano de las Penas" },
    [1437] = { enUS = "Wetlands", deDE = "Sumpfland", frFR = "Les Paluns", esES = "Los Humedales" },
    [1438] = "Teldrassil",
    [1439] = { enUS = "Darkshore", deDE = "Dunkelküste", frFR = "Sombrivage", esES = "Costa Oscura" },
    [1440] = { enUS = "Ashenvale", frFR = "Orneval", esES = "Vallefresno" },
    [1442] = { enUS = "Stonetalon Mountains", deDE = "Steinkrallengebirge", frFR = "Les Serres-Rocheuses", esES = "Sierra Espolón" },
    [1443] = { enUS = "Desolace", frFR = "Désolace" },
    [1444] = { enUS = "Feralas", frFR = "Féralas" },
    [1445] = { enUS = "Dustwallow Marsh", deDE = "Marschen von Dustwallow", frFR = "Marécage d'Âprefange", esES = "Marjal Revolcafango" },
    [1446] = "Tanaris",
    [1448] = { enUS = "Felwood", deDE = "Teufelswald", frFR = "Gangrebois", esES = "Frondavil" },
    [1450] = { enUS = "Moonglade", frFR = "Reflet-de-Lune", esES = "Claro de la Luna" },
    [1453] = { enUS = "Stormwind City", deDE = "Stormwind", frFR = "Hurlevent", esES = "Ciudad de Ventormenta" },
    [1454] = "Orgrimmar",
    [1455] = { enUS = "Ironforge", frFR = "Forgefer", esES = "Forjaz" },
    [1456] = { enUS = "Thunder Bluff", deDE = "Donnerfels", frFR = "Pitons-du-Tonnerre", esES = "Cima del Trueno" },
    [1457] = "Darnassus",
    [1458] = { enUS = "Undercity", frFR = "Fossoyeuse", esES = "Entrañas" },
    [2482] = { enUS = "Mount Hyjal", deDE = "Hyjal", frFR = "Mont Hyjal", esES = "Monte Hyjal" },
    [2521] = { enUS = "Zephras Isle", deDE = "Insel Zephras", frFR = "Île de Zéphras", esES = "Isla de Zephras" },
    [2548] = { enUS = "Riverglades", deDE = "Flusslande", frFR = "Rives Claires", esES = "Clarofluvial" },
}

local function npc(side, map, x, y, name, place)
    return { side = side, map = map, zone = zones[map], x = x, y = y, name = name, place = place }
end

local linzy = npc(A, 1416, 18.5, 62.4, { enUS = "Linzy Blackbolt", frFR = "Linzy Noirboulon", esES = "Linzy Pernonegro" }, "Dalaran")
local shurome = npc(BOTH, 1448, 51.5, 82.0, { enUS = "Master Mycologist Shurome", deDE = "Meistermykologe Shurome", frFR = "Maître mycologue Shurome", esES = "Maestro micólogo Shurome" }, { enUS = "Emerald Sanctuary", deDE = "Das Smaragdrefugium", frFR = "Sanctuaire d'émeraude", esES = "Santuario Esmeralda" })
local charles = npc(A, 1416, 17.7, 60.3, { enUS = "Charles Worth", esES = "Charles Valor" }, "Dalaran")
local kaylaena = npc(BOTH, 2482, 60.1, 61.2, { enUS = "Kaylaena Springwhisper", frFR = "Kaylaena Murmeprintemps", esES = "Kaylaena Susurro Primaveral" })
local vanessa = npc(A, 1416, 16.8, 62.3, { enUS = "Vanessa Sellers", esES = "Vanessa Comercios" }, "Dalaran")

-- The same gathering trainers teach every rank past Apprentice.
local function gathering(trainers)
    return { [75] = trainers, [150] = trainers, [225] = trainers }
end

ns.TrainingRoutes = {
    ALCHEMY = {
        [75] = {
            level = 10,
            npc(A, 1453, 55.7, 86.1, { enUS = "Lilyssia Nightbreeze", esES = "Lilyssia Brisa Nocturna" }),
            npc(A, 1455, 66.6, 55.7, { enUS = "Tally Berryfizz", esES = "Tally Burbubaya" }),
            npc(A, 1457, 56.4, 24.2, { enUS = "Sylvanna Forestmoon", esES = "Sylvanna Bosqueluna" }),
            npc(H, 1454, 56.8, 33.0, "Yelmak"),
            npc(H, 1458, 50.9, 74.6, { enUS = "Doctor Marsh", deDE = "Doktor Marsh", frFR = "Docteur Marsh" }),
            npc(H, 1456, 46.6, 33.2, { enUS = "Bena Winterhoof", esES = "Bena Pezuña Invernal" }),
            npc(H, 1424, 61.6, 19.2, "Serge Hinott"),
            npc(BOTH, 1434, 28.0, 78.0, "Jaxin Chong", { enUS = "Booty Bay", frFR = "Baie-du-Butin", esES = "Bahía del Botín" }),
            npc(A, 1440, 50.9, 67.1, "Kylanna"),
            npc(A, 1445, 63.9, 47.6, { enUS = "Alchemist Narett", deDE = "Alchimist Narett", frFR = "Alchimiste Narett", esES = "Alquimista Narett" }),
            linzy,
            shurome,
        },
        [150] = {
            level = 20,
            npc(A, 1457, 54.9, 24.0, "Ainethil"),
            npc(H, 1458, 47.8, 73.3, { enUS = "Doctor Herbert Halsey", deDE = "Doktor Herbert Halsey", frFR = "Docteur Herbert Halsey" }),
            linzy,
            shurome,
        },
        [225] = {
            level = 35,
            npc(A, 1444, 32.6, 43.8, { enUS = "Kylanna Windwhisper", esES = "Kylanna Vientosusurro" }, { enUS = "Feathermoon Stronghold", deDE = "Festung Feathermoon", frFR = "Bastion de Pennelune", esES = "Bastión Plumaluna" }),
            npc(H, 1435, 48.5, 55.9, "Rogvar", { enUS = "Stonard", frFR = "Pierrêche", esES = "Rocal" }),
            shurome,
        },
    },
    BLACKSMITHING = {
        [75] = {
            level = 10,
            npc(A, 1453, 63.7, 37.0, { enUS = "Therum Deepforge", esES = "Therum Forjahonda" }),
            npc(A, 1455, 52.4, 42.5, { enUS = "Rotgath Stonebeard", esES = "Rotgath Barbapétrea" }),
            npc(H, 1454, 79.6, 23.3, { enUS = "Snarl", esES = "Gruños" }),
            npc(H, 1458, 61.3, 30.6, "James Van Brunt"),
            npc(H, 1456, 39.4, 55.1, { enUS = "Karn Stonehoof", esES = "Karn Pezuñapétrea" }),
            npc(A, 1431, 74.0, 48.5, { enUS = "Clarise Gnarltree", esES = "Clarise Nudárbol" }),
            npc(H, 1413, 51.3, 28.9, "Traugh"),
            npc(BOTH, 2521, 65.5, 80.3, { enUS = "Daeann Steelwind", frFR = "Daeann Aile-d'acier", esES = "Daeann Vientoférreo" }),
            npc(H, 1420, 21.2, 45.7, { enUS = "Angus Hammerhand", frFR = "Angus Mainmartel", esES = "Angus Manomartillo" }),
        },
        [150] = {
            level = 20,
            npc(A, 1455, 52.5, 41.5, { enUS = "Bengus Deepforge", esES = "Bengus Forjahonda" }),
            npc(H, 1454, 82.3, 23.0, { enUS = "Saru Steelfury", esES = "Saru Furiacerada" }),
        },
        [225] = {
            level = 35,
            npc(BOTH, 1434, 29.0, 75.6, { enUS = "Brikk Keencraft", esES = "Brikk Finoficio" }, { enUS = "Booty Bay", frFR = "Baie-du-Butin", esES = "Bahía del Botín" }),
        },
    },
    ENCHANTING = {
        [75] = {
            level = 10,
            npc(A, 1453, 52.9, 74.5, "Lucan Cordell"),
            npc(A, 1455, 59.8, 45.5, { enUS = "Gimble Thistlefuzz", esES = "Gimble Cardopelusa" }),
            npc(A, 1457, 58.4, 13.1, "Taladan"),
            npc(H, 1454, 53.9, 38.7, "Godan"),
            npc(H, 1458, 62.5, 61.8, "Lavinia Crowe"),
            npc(H, 1456, 44.9, 37.5, { enUS = "Teg Dawnstrider", esES = "Teg Caminalba" }),
            npc(A, 1444, 31.6, 44.3, { enUS = "Xylinnia Starshine", esES = "Xylinnia Brillestelar" }),
            vanessa,
        },
        [150] = {
            level = 20,
            npc(A, 1429, 64.9, 70.7, { enUS = "Kitta Firewind", esES = "Kitta Vientofuego" }, { enUS = "Tower of Azora", deDE = "Turm von Azora", frFR = "Tour d'Azora", esES = "Torre de Azora" }),
            npc(H, 1442, 49.2, 57.2, "Hgarth", { enUS = "Sun Rock Retreat", deDE = "Sonnenfels", frFR = "Retraite de Roche-Soleil", esES = "Refugio Roca del Sol" }),
            vanessa,
            npc(A, 2548, 66.2, 83.4, { enUS = "Melanie Sable", frFR = "Mélanie Sable" }, { enUS = "Farholde Keep", deDE = "Burg Farholde", frFR = "Donjon de Fort-Lointain", esES = "Castillo de Farholde" }),
        },
        [225] = {
            level = 35,
            hint = "TIP_TRAIN_ANNORA",
            { name = "Annora", zone = "Uldaman" },
        },
    },
    ENGINEERING = {
        [75] = {
            level = 10,
            npc(A, 1453, 62.1, 30.3, { enUS = "Lilliam Sparkspindle", esES = "Lilliam Chispeje" }),
            npc(A, 1455, 67.5, 42.9, { enUS = "Trixie Quikswitch", esES = "Trixie Cambioyá" }),
            npc(H, 1454, 76.0, 25.4, "Nogg"),
            npc(H, 1458, 76.1, 74.0, "Franklin Lloyd"),
            npc(A, 1431, 77.4, 48.8, { enUS = "Finbus Geargrind", esES = "Finbus Rompegranajes" }),
            kaylaena,
        },
        [150] = {
            level = 20,
            npc(A, 1455, 68.5, 43.5, { enUS = "Springspindle Fizzlegear", esES = "Muello Saltarín" }),
            npc(H, 1454, 76.2, 25.2, "Roxxik"),
            kaylaena,
        },
        [225] = {
            level = 35,
            npc(BOTH, 1446, 52.3, 27.7, { enUS = "Buzzek Bracketswing", esES = "Buzzek Giracorchete" }, "Gadgetzan"),
            kaylaena,
        },
    },
    LEATHERWORKING = {
        [75] = {
            level = 10,
            npc(A, 1453, 71.7, 63.0, { enUS = "Simon Tanner", esES = "Simon Peletero" }),
            npc(A, 1455, 40.2, 33.7, { enUS = "Fimble Finespindle", esES = "Fimble Bueneje" }),
            npc(A, 1457, 64.8, 21.8, "Faldron"),
            npc(H, 1454, 62.8, 44.1, "Karolek"),
            npc(H, 1458, 70.2, 57.4, "Arthur Moore"),
            npc(H, 1456, 42.3, 42.6, "Tarn"),
            npc(H, 1434, 31.7, 28.9, { enUS = "Brawn", esES = "Mole" }),
            npc(H, 1413, 44.8, 59.5, { enUS = "Krulmoo Fullmoon", esES = "Krulmoo Lunallena" }),
            npc(A, 1440, 36.0, 52.1, { enUS = "Aayndia Floralwind", esES = "Aayndia Vientofloral" }),
            npc(BOTH, 2521, 63.7, 80.7, { enUS = "Emerii Tallgust", frFR = "Emerii Ventehaut", esES = "Emerii Ráfaga Imponente" }),
        },
        [150] = {
            level = 20,
            npc(A, 1457, 64.4, 21.5, "Telonis"),
            npc(H, 1456, 41.5, 42.6, "Una"),
        },
        [225] = {
            level = 35,
            npc(A, 1425, 13.4, 43.5, { enUS = "Drakk Stonehand", esES = "Drakk Petramano" }, { enUS = "Aerie Peak", frFR = "Nid-de-l'Aigle", esES = "Pico Nidal" }),
            npc(H, 1444, 74.4, 43.1, { enUS = "Hahrana Ironhide", esES = "Hahrana Pielférrea" }, { enUS = "Camp Mojache", esES = "Campamento Mojache" }),
        },
    },
    TAILORING = {
        [75] = {
            level = 10,
            npc(A, 1453, 52.2, 83.1, "Sellandus"),
            npc(A, 1455, 43.1, 29.4, { enUS = "Jormund Stonebrow", esES = "Jormund Petrocejas" }),
            npc(A, 1457, 63.4, 22.4, "Me'lynn"),
            npc(H, 1454, 63.6, 49.9, "Magar"),
            npc(H, 1458, 70.0, 30.6, "Rhiannon Davis"),
            npc(H, 1456, 44.5, 45.4, "Tepa"),
            npc(BOTH, 1434, 28.8, 76.8, { enUS = "Grarnik Goodstitch", esES = "Grarnik Cortefino" }, { enUS = "Booty Bay", frFR = "Baie-du-Butin", esES = "Bahía del Botín" }),
            npc(H, 1413, 44.9, 59.4, "Mahani"),
            charles,
            npc(BOTH, 2521, 44.9, 44.3, { enUS = "Taleen Shimmerthread", frFR = "Taleen Fil-Luisant", esES = "Taleen Pañobrillante" }),
            npc(BOTH, 2521, 64.4, 81.2, { enUS = "Othesia Evengale", frFR = "Othesia Trombecalme", esES = "Othesia Vendaval del Atardecer" }),
        },
        [150] = {
            level = 20,
            npc(A, 1453, 53.1, 81.3, "Georgio Bolero"),
            npc(H, 1458, 70.8, 30.7, "Josef Gregorian"),
            charles,
        },
        [225] = {
            level = 35,
            npc(A, 1445, 66.2, 51.8, { enUS = "Timothy Worthington", esES = "Timoteo Valión" }, { enUS = "Theramore Isle", deDE = "Die Insel Theramore", frFR = "Ile de Theramore", esES = "Isla de Theramore" }),
            npc(H, 1424, 63.8, 20.8, "Daryl Stack", { enUS = "Tarren Mill", deDE = "Tarrens Mühle", frFR = "Moulin-de-Tarren", esES = "Molino Tarren" }),
        },
    },
    MINING = gathering({
        npc(A, 1453, 59.3, 37.8, { enUS = "Gelman Stonehand", esES = "Gelman Petramano" }),
        npc(A, 1455, 50.0, 26.3, { enUS = "Geofram Bouldertoe", esES = "Geofram Dedorroca" }),
        npc(H, 1454, 73.1, 26.1, "Makaru"),
        npc(H, 1458, 56.0, 37.5, "Brom Killian"),
        npc(H, 1456, 34.4, 57.9, { enUS = "Brek Stonehoof", esES = "Brek Pezuñapétrea" }),
        npc(A, 1432, 37.0, 47.8, { enUS = "Brock Stoneseeker", esES = "Brock Buscapiedras" }),
        npc(A, 1426, 69.3, 55.5, { enUS = "Dank Drizzlecut", esES = "Dank Cortefiel" }),
        npc(A, 1431, 74.0, 49.6, "Matt Johnson"),
        npc(H, 1411, 51.8, 40.9, "Krunn"),
        npc(H, 1421, 43.4, 40.5, "Johan Focht"),
        npc(A, 1426, 50.0, 50.3, { enUS = "Yarr Hammerstone", esES = "Yarr Martillal" }),
        npc(A, 1439, 38.3, 41.0, { enUS = "Kurdram Stonehammer", esES = "Kurdram Rocamartillo" }),
        npc(BOTH, 1446, 51.1, 28.1, "Pikkle", "Gadgetzan"),
        npc(BOTH, 2521, 65.4, 80.5, { enUS = "Halavuul Cragwind", frFR = "Halavuul Combevent", esES = "Halavuul Riscoviento" }),
        npc(BOTH, 2548, 77.7, 51.9, "Grungle"),
        npc(BOTH, 2521, 44.8, 44.6, { enUS = "Messana Crestwind", frFR = "Messana Vent-de-Crête", esES = "Messana Ventoblasón" }),
    }),
    HERBALISM = gathering({
        npc(A, 1453, 54.3, 84.1, "Tannysa"),
        npc(A, 1455, 55.9, 59.1, { enUS = "Reyna Stonebranch", esES = "Reyna Ramapiedra" }),
        npc(A, 1457, 48.0, 68.0, { enUS = "Firodren Mooncaller", esES = "Firodren Llamaluna" }),
        npc(H, 1454, 55.6, 39.5, "Jandi"),
        npc(H, 1458, 54.0, 49.5, "Martha Alliestar"),
        npc(H, 1456, 50.0, 40.4, { enUS = "Komin Winterhoof", esES = "Komin Pezuña Invernal" }),
        npc(A, 1453, 31.5, 62.6, "Shylamiir"),
        npc(A, 1433, 16.6, 45.8, "Alma Jainrose"),
        npc(BOTH, 1434, 27.7, 77.9, { enUS = "Flora Silverwind", esES = "Flora Ventargento" }, { enUS = "Booty Bay", frFR = "Baie-du-Butin", esES = "Bahía del Botín" }),
        npc(A, 1429, 40.0, 48.4, { enUS = "Herbalist Pomeroy", deDE = "Kräuterkundige Pomeroy", frFR = "Herboriste Pomeroy", esES = "Herborista Pomarrosa" }),
        npc(A, 1437, 8.0, 55.8, { enUS = "Telurinon Moonshadow", esES = "Telurinon Sombraluna" }),
        npc(A, 1432, 36.5, 48.5, { enUS = "Kali Healtouch", esES = "Kali Sanatoque" }),
        npc(H, 1420, 59.8, 52.1, "Faruza"),
        npc(H, 1424, 61.7, 19.5, { enUS = "Aranae Venomblood", esES = "Aranae Sangreveneno" }),
        npc(H, 1434, 32.3, 27.4, "Angrun"),
        npc(H, 1411, 55.4, 75.1, "Mishiki"),
        npc(A, 1438, 57.7, 60.6, { enUS = "Malorne Bladeleaf", esES = "Malorne Filohoja" }),
        npc(A, 1440, 50.7, 67.2, { enUS = "Cylania Rootstalker", esES = "Acecharaíces Cilania" }),
        npc(A, 1445, 64.0, 47.5, { enUS = "Brant Jasperbloom", esES = "Brant Brotojaspe" }),
        npc(H, 1444, 76.0, 43.3, "Ruw"),
        npc(BOTH, 1450, 45.4, 47.0, "Malvor"),
        npc(BOTH, 2521, 57.9, 75.5, { enUS = "Syriel Nightrain", frFR = "Syriel Noctepluie", esES = "Syriel Nochelluvia" }),
        npc(BOTH, 2521, 43.0, 43.5, { enUS = "Halassa Fernbreeze", frFR = "Halasse Fougebrise", esES = "Halassa Brisafronda" }),
        npc(A, 1416, 18.4, 63.2, "Edward Egan", "Dalaran"),
    }),
    SKINNING = gathering({
        npc(A, 1453, 72.1, 62.2, "Maris Granger"),
        npc(A, 1455, 39.9, 32.5, { enUS = "Balthus Stoneflayer", frFR = "Ecorchepierre Balthus", esES = "Balthus Cazarrocas" }),
        npc(A, 1457, 64.1, 22.3, "Eladriel"),
        npc(H, 1454, 63.4, 45.4, "Thuwd"),
        npc(H, 1458, 70.2, 59.2, "Killian Hagey"),
        npc(H, 1456, 44.4, 43.1, "Mooranta"),
        npc(A, 1438, 42.1, 50.0, { enUS = "Radnaal Maneweaver", esES = "Radnaal Tejecrín" }),
        npc(A, 1440, 50.0, 67.3, "Jayla"),
        npc(H, 1420, 65.6, 60.0, "Rand Rhobart"),
        npc(H, 1412, 45.0, 61.4, { enUS = "Yonn Deepcut", esES = "Yonn Llagaprofunda" }),
        npc(A, 1433, 83.7, 71.3, "Wilma Ranthal"),
        npc(A, 1429, 46.2, 62.2, { enUS = "Helene Peltskinner", esES = "Helene Desollapelambres" }),
        npc(H, 1413, 45.1, 59.1, "Dranh"),
        npc(H, 1444, 74.5, 43.0, { enUS = "Kulleg Stonehorn", esES = "Kulleg Cuernopiedra" }),
        npc(H, 1443, 23.2, 69.7, "Malux"),
        npc(BOTH, 2521, 59.6, 76.1, { enUS = "Ishlee Breezewhisper", frFR = "Ishlee Murmebrise", esES = "Ishlee Brisasusurro" }),
        npc(BOTH, 2521, 43.3, 43.4, { enUS = "Mendalass Tattermend", frFR = "Mendalass Racommode", esES = "Mendalass Coseandrajo" }),
    }),
    FIRST_AID = {
        [75] = {
            npc(A, 1453, 53.0, 44.7, "Shaina Fuller"),
            npc(A, 1455, 55.1, 58.3, { enUS = "Nissa Firestone", esES = "Nissa Pirorroca" }),
            npc(A, 1457, 51.7, 12.2, "Dannelor"),
            npc(H, 1454, 34.2, 84.6, "Arnok"),
            npc(H, 1458, 73.2, 55.1, "Mary Edras"),
            npc(H, 1456, 29.7, 21.2, { enUS = "Pand Stonebinder", esES = "Pand Amarrapiedra" }),
            npc(A, 1426, 47.2, 52.6, "Thamner Pol"),
            npc(A, 1429, 43.4, 65.5, "Michelle Belle"),
            npc(A, 1437, 10.8, 61.4, { enUS = "Fremal Doohickey", esES = "Fremal Tornichup" }),
            npc(H, 1420, 61.8, 52.8, { enUS = "Nurse Neela", deDE = "Schwester Neela", frFR = "Infirmière Neela", esES = "Enfermera Neela" }),
            npc(H, 1412, 46.1, 64.0, { enUS = "Vira Younghoof", esES = "Vira Jovenpezuña" }),
            npc(H, 1411, 54.2, 41.9, "Rawrk"),
            npc(A, 1438, 55.3, 56.8, "Byancie"),
            npc(A, 1416, 17.2, 61.1, { enUS = "Angelique Butler", frFR = "Angélique Bouteleur", esES = "Angelique Mayordomo" }, "Dalaran"),
            npc(BOTH, 2521, 63.2, 72.6, { enUS = "Melasa Fairmend", frFR = "Melasa Bonsoin", esES = "Melasa Aliviojusto" }),
            npc(BOTH, 2521, 43.1, 46.3, { enUS = "Naleeia Tattermend", frFR = "Naleeia Racommode", esES = "Naleeia Coseandrajo" }),
        },
        [150] = {
            book = 16084, title = "TIP_BOOK_FIRST_AID",
            npc(A, 1417, 27.0, 58.8, { enUS = "Deneb Walker", esES = "Deneb Camino" }, { enUS = "Stromgarde Keep", deDE = "Burg Stromgarde", frFR = "Donjon de Stromgarde", esES = "Castillo de Stromgarde" }),
            npc(H, 1445, 36.4, 30.4, "Balai Lok'Wein", { enUS = "Brackenwall Village", deDE = "Brackenwall", frFR = "Mur-de-Fougères", esES = "Poblado Murohelecho" }),
        },
        [225] = {
            level = 35,
            title = { Alliance = "TIP_QUEST_FIRST_AID", Horde = "TIP_QUEST_FIRST_AID_HORDE" },
            npc(A, 1445, 67.8, 49.0, { enUS = "Doctor Gustaf VanHowzen", deDE = "Doktor Gustaf Van Howzen", frFR = "Docteur Gustaf VanHowzen" }, { enUS = "Theramore Isle", deDE = "Die Insel Theramore", frFR = "Ile de Theramore", esES = "Isla de Theramore" }),
            npc(H, 1417, 73.4, 36.9, { enUS = "Doctor Gregory Victor", deDE = "Doktor Gregory Victor", frFR = "Docteur Gregory Victor", esES = "Doctor Gregory Víctor" }, { enUS = "Hammerfall", frFR = "Trépas-d'Orgrim", esES = "Sentencia" }),
        },
    },
    COOKING = {
        [75] = {
            npc(A, 1453, 78.2, 53.1, { enUS = "Stephen Ryback", esES = "Stephen Lomocenteno" }),
            npc(A, 1455, 60.1, 36.4, "Daryl Riknussun"),
            npc(A, 1457, 49.0, 21.2, "Alegorn"),
            npc(H, 1454, 57.4, 54.0, "Zamja"),
            npc(H, 1458, 62.1, 44.9, "Eunice Burch"),
            npc(H, 1456, 50.7, 53.1, { enUS = "Aska Mistrunner", esES = "Aska Correbruma" }),
            npc(A, 1426, 68.4, 54.5, { enUS = "Cook Ghilm", deDE = "Koch Ghilm", frFR = "Cuisinier Ghilm", esES = "Cocinero Ghilm" }),
            npc(H, 1434, 31.3, 28.0, "Mudduk"),
            npc(A, 1429, 44.4, 66.0, "Tomas"),
            npc(A, 1426, 47.7, 52.3, "Gremlock Pilsnor"),
            npc(H, 1412, 44.9, 61.7, { enUS = "Pyall Silentstride", esES = "Pyall Trancosilencio" }),
            npc(A, 1433, 17.7, 43.5, { enUS = "Crystal Boughman", esES = "Ramacho de cristal" }),
            npc(H, 1411, 51.1, 42.5, { enUS = "Cook Torka", deDE = "Koch Torka", frFR = "Cuisinier Torka", esES = "Cocinero Torka" }),
            npc(A, 1438, 57.1, 61.3, "Zarrin"),
            npc(H, 1413, 55.3, 31.8, "Duhng"),
            npc(BOTH, 2521, 43.9, 43.8, { enUS = "Zerril Softbreeze", frFR = "Zerril Douce-Brise", esES = "Zerril Brisaleve" }),
            npc(A, 1416, 12.6, 65.8, "Katherine Lee", "Dalaran"),
            npc(H, 2548, 58.6, 44.6, "Gorg"),
            npc(BOTH, 2521, 60.6, 72.7, { enUS = "Nyalah Brightfire", frFR = "Nyalah Feu-Ardent", esES = "Nyalah Brillofuego" }),
            npc(H, 1420, 61.8, 51.4, "William Pickman"),
            npc(A, 1416, 20.8, 74.7, "Paige", "Dalaran"),
        },
        [150] = {
            book = 16072, title = "TIP_BOOK_COOKING",
            npc(A, 1440, 49.4, 67.0, "Shandrina", { enUS = "Silverwind Refuge", deDE = "Silberwindzuflucht", frFR = "Refuge de Vent-argent", esES = "Refugio Brisa de Plata" }),
            npc(H, 1443, 26.2, 69.8, "Wulan", { enUS = "Shadowprey Village", deDE = "Shadowprey", frFR = "Proie-de-l'Ombre", esES = "Aldea Cazasombras" }),
        },
        [225] = {
            level = 35,
            title = "TIP_QUEST_COOKING",
            npc(BOTH, 1446, 52.6, 28.1, { enUS = "Dirge Quikcleave", esES = "Dirge Hojágil" }, "Gadgetzan"),
        },
    },
    FISHING = {
        [75] = {
            level = 10,
            npc(A, 1453, 55.0, 69.7, "Arnold Leland"),
            npc(A, 1455, 48.1, 6.9, { enUS = "Grimnur Stonebrand", esES = "Grimnur Marcapedra" }),
            npc(A, 1457, 47.9, 56.6, "Astaia"),
            npc(H, 1454, 69.8, 29.2, "Lumak"),
            npc(H, 1458, 80.7, 31.3, { enUS = "Armand Cromwell", esES = "Armand Cromaljibe" }),
            npc(H, 1456, 56.1, 46.4, { enUS = "Kah Mistrunner", esES = "Kah Correbruma" }),
            npc(A, 1429, 47.6, 62.3, "Lee Brown"),
            npc(A, 1433, 21.9, 51.1, { enUS = "Matthew Hooper", esES = "Matías Arero" }),
            npc(A, 1432, 40.5, 39.7, { enUS = "Warg Deepwater", esES = "Warg Aguahonda" }),
            npc(A, 1426, 35.5, 40.2, "Paxton Ganter"),
            npc(A, 1424, 50.3, 64.0, "Donald Rabonne"),
            npc(BOTH, 1434, 27.5, 77.1, { enUS = "Myizz Luckycatch", esES = "Myizz Buenapieza" }, { enUS = "Booty Bay", frFR = "Baie-du-Butin", esES = "Bahía del Botín" }),
            npc(A, 1437, 8.1, 58.6, "Harold Riggs"),
            npc(A, 1438, 55.9, 93.5, { enUS = "Androl Oakhand", esES = "Androl Manorroble" }),
            npc(H, 1420, 67.2, 51.0, "Clyde Kellen"),
            npc(H, 1412, 44.2, 63.8, { enUS = "Uthan Stillwater", esES = "Uthan Aguaserena" }),
            npc(H, 1411, 53.3, 81.6, "Lau'Tiki"),
            npc(A, 1444, 32.3, 41.6, "Brannock"),
            npc(H, 1443, 22.7, 72.4, "Lui'Mala"),
            npc(H, 1440, 10.8, 33.7, "Kil'Hiwana"),
            npc(H, 1425, 80.3, 81.5, { enUS = "Katoom the Angler", deDE = "Katoom der Angler", frFR = "Katoom le pêcheur", esES = "Katoom el Pescador" }),
            npc(BOTH, 2521, 45.0, 48.4, { enUS = "Fenn Fairweather", frFR = "Fenn Beautemps", esES = "Fenn Buentiempo" }),
            npc(BOTH, 2521, 63.3, 75.7, { enUS = "Baelann Swiftcurrent", frFR = "Baelann Vif-Courant", esES = "Baelann Corriente Presta" }),
            npc(BOTH, 2548, 79.3, 54.8, "Krix"),
        },
        [150] = {
            level = 20,
            book = 16083, title = "TIP_BOOK_FISHING",
            npc(BOTH, 1434, 27.4, 77.0, { enUS = "Old Man Heming", frFR = "Vieil Heming", esES = "Viejo Heming" }, { enUS = "Booty Bay", frFR = "Baie-du-Butin", esES = "Bahía del Botín" }),
        },
        [225] = {
            level = 35,
            title = "TIP_QUEST_FISHING",
            npc(BOTH, 1445, 58.6, 60.1, "Nat Pagle", { enUS = "Tidefury Cove", deDE = "Tidefury-Bucht", frFR = "Crique du Mascaret", esES = "Cala Furiamarea" }),
        },
    },
}
