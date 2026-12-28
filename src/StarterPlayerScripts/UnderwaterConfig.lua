-- Только клиент океана. В Studio одноимённый Bool-атрибут Workspace
-- перекрывает флаг, в опубликованной игре атрибут не учитывается.
local rgb = Color3.fromRGB
return {
    UNDERWATER_ENABLED = false,
    hysteresis = .09, -- студа в обе стороны до поправки ближней плоскости
    enter = .16, exit = .21, wash = .24, peak = .038, blur = 9,
    jump = 64, -- перенос камеры без перехода через поверхность
    deep = 12, -- около 4 м
    shallowTint = rgb(143, 235, 248), deepTint = rgb(114, 205, 241),
    shallowFog = rgb(9, 119, 170), deepFog = rgb(9, 74, 152),
    toxicTint = rgb(155, 250, 170), toxicFog = rgb(22, 126, 91),
    black = rgb(0, 0, 0), white = rgb(255, 255, 255),
    night = .48, storm = .23, stormLight = .76, deepLight = .55,
    saturation = .09, contrast = .035, washLift = .055,

    lowQuality = 3, mediumQuality = 6,
    full = { shafts = 3, glints = 5, bubbles = 6, hz = 30 },
    phone = { shafts = 1, glints = 2, bubbles = 3, hz = 18 },
    reduced = { shafts = 0, glints = 0, bubbles = 0 },
    texture = "rbxasset://textures/particles/smoke_main.dds",
    lightColor = rgb(175, 244, 255),
    -- Сдвиг поперёк взгляда, удаление, ширина и наклон столба света.
    rays = { { -5, 16, 5, 3 }, { 9, 23, 8, 4 }, { -11, 19, 3, 2 } },
    rayLength = 36, spread = 1.8, drift = 2.4, driftSpeed = .47, rayAlpha = .14,
    surfaceOffset = .06, minReach = 3, sunSlope = .38,
    glintSize = .68, glintSpacing = .16, glintSpeed = 1.8,
    glintDrift = .18, glintWidth = .075, glintAlpha = .64,
    haloLength = .94, haloWidth = .72, haloAlpha = .42,
    bubbleSize = .064, bubbleRise = 2.1, bubbleSpan = 4.5, bubbleSpread = .64,
    bubbleNear = 3, bubbleFar = 7, bubbleAlpha = .43, bubbleDrift = .19,
}
