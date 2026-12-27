-- Звуки ядовитого острова. Исходники: sounds/poison_cove.
-- Roblox Audio IDs; доступ выдан игре 10046970904.
local M = {}

M.IDS = {
	Acid_Water = 128857603761964,
	Blade_Ring = 104137734647755,
	Body_Fall = 113449543095264,
	C_Anything = 85482600395166,
	C_Pain = 95215594570187,
	C_Please = 84175342872211,
	C_Thanks = 106780038250610,
	Captive_Breath = 122689147985682,
	Captive_Gulp = 77906901085669,
	Captive_Sob = 128442848787997,
	Captive_Tremble = 81360302339597,
	Detected_Sting = 115681004395417,
	Final_Chord = 120480358886566,
	Gear_Rustle = 95546894076582,
	Gulls = 73181880468461,
	Impact_Boom = 116345987075594,
	Kick_Whoosh = 87473596578299,
	Mission_Music = 127216645001359,
	Ocean_Surf = 71849347535261,
	P_Alarm = 105078096413002,
	P_AlarmRun = 111930691778994,
	P_Beg = 82701902201162,
	P_NoOne = 99270056661188,
	P_Station = 70683124168834,
	P_Still = 80931845192723,
	P_Tide = 100668963464988,
	Pipe_Flow = 125688566539790,
	Pirate_Grunt = 82985625394086,
	Pirate_Laugh = 115375805426938,
	Poison_Splash = 86213455648958,
	Radio_Buzz = 130119307956684,
	Radio_Handler = 124047035427122,
	Radio_Lower = 73204397862649,
	Radio_Off = 103840992776471,
	Radio_On = 107314759513278,
	Radio_Raise = 121675658165958,
	Radio_Ring = 94291557742036,
	Radio_Static = 84953907547598,
	Rope_Saw = 107965708246161,
	Rope_Snap = 98725760749012,
	Rush_Whoosh = 101953035298509,
	Station_Hum = 140153250155014,
	Step_Grass_1 = 79309824403574,
	Step_Grass_2 = 74578674174161,
	Step_Grass_3 = 111184842233591,
	Sword_Draw = 72500872092356,
	Sword_Swish = 105135165481279,
	Tension_Music = 106092317183869,
	Wind_Palms = 128198030533800,
}

function M.id(name)
	local id = assert(M.IDS[name], "Unknown PoisonCove sound: " .. tostring(name))
	return "rbxassetid://" .. id
end

return M
