-- Published texture IDs are filled by the asset packaging tool. No local files at runtime.
local Assets = {
	Jet = "rbxassetid://116358272134801",
	Aura = "rbxassetid://119120382032713",
	Aura64 = "rbxassetid://83635604856870",
	Splash64 = "rbxassetid://88346005786603",
}

function Assets.flipbook(emitter, texture, loop)
	emitter.Texture = texture
	emitter.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	emitter.FlipbookMode = loop and Enum.ParticleFlipbookMode.Loop or Enum.ParticleFlipbookMode.OneShot
	emitter.FlipbookFramerate = NumberRange.new(28, 30)
	emitter.FlipbookStartRandom = loop
	emitter:SetAttribute("AnimationFrames", 64)
end

return Assets
