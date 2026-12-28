"""Монтаж исходных кадров Blender и тех же акцентов, что использует ArmView."""
from pathlib import Path
import json
import sys
import bpy

out = Path(__file__).resolve().parents[2] / "out"
suffix = "_r15" if "r15" in sys.argv else ""
data = json.loads((out/("arms"+suffix+"-poses.json")).read_text(encoding="utf-8"))
fps = data["fps"]
clips = data["clips"]


def assemble(short):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    tag = ("reload" if short else "arms")+suffix
    files, events, start = [],[],0
    for clip in clips:
        frames = clip["frames"]
        # Для короткой версии оставляем вход, один полный цикл и возврат в стойку.
        lo = 52 if short and clip["id"] not in ("RPG","Ostroga") else 0
        hi = 108 if short and clip["id"]=="RPG" else len(frames)
        for t, key in clip["events"]:
            if lo<=t<hi:
                events.append((len(files)+t-lo,clip["id"],key))
        files += [out/("frames"+suffix)/f"F{i+start+1:04d}.jpg" for i in range(lo,hi)]
        start += len(frames)
    assert all(f.is_file() for f in files)
    sc = bpy.context.scene
    sequencer = sc.sequence_editor_create()
    strips = sequencer.strips if hasattr(sequencer,"strips") else sequencer.sequences
    sc.render.resolution_x,sc.render.resolution_y,sc.render.resolution_percentage = 1280,720,100
    sc.render.fps = fps
    sc.frame_start,sc.frame_end = 1,len(files)
    track = strips.new_image("Кадры",str(files[0]),channel=1,frame_start=1)
    for f in files[1:]:
        track.elements.append(f.name)
    track.frame_final_duration = len(files)
    # Дым и ореол рисуются с мягким краем в линейке отснятых кадров.
    fx = strips.new_image("Дым",str(out/("puffs"+suffix)/(files[0].stem+".png")),channel=2,frame_start=1)
    for f in files[1:]:
        fx.elements.append(f.stem+".png")
    fx.frame_final_duration = len(files)
    fx.transform.scale_x = fx.transform.scale_y = 2
    fx.blend_type = "ALPHA_OVER"
    if not short:
        # Врезки под линией ствола. Отдельная камера на мишени, тот же кадр выстрела.
        surfaces = ["wood","metal","cloth","sand","water"]
        for i,clip in enumerate(clips):
            key = clip["id"]
            shots = [t for t,k,c in events if k==key and c.startswith("fire")]
            if key=="RPG":
                shots = [t for t,k,c in events if k==key and c=="boom"]
            for j,t in enumerate(shots):
                kind = {"RPG":"column","Rem":"pellet"}.get(key,surfaces[(i+j)%len(surfaces)])
                length = min(23 if kind=="column" else 15, shots[j+1]-t if j+1<len(shots) else 24)
                fileset = [out/"hits"/f"{kind}{f:02}.jpg" for f in range(length)]
                assert all(f.is_file() for f in fileset)
                window = strips.new_image(kind,str(fileset[0]),channel=3,frame_start=t+1)
                for f in fileset[1:]:
                    window.elements.append(f.name)
                window.frame_final_duration = length
                window.transform.offset_x = -440 if key in ("Piton","Rem") else 440
                window.transform.offset_y = -165
                window.blend_type = "ALPHA_OVER"
    sc.render.image_settings.file_format = "FFMPEG"
    ff = sc.render.ffmpeg
    ff.format,ff.codec,ff.audio_codec = "MPEG4","H264","NONE"
    ff.constant_rate_factor = "HIGH"
    ff.ffmpeg_preset = "REALTIME"
    sc.render.filepath = str(out/(tag+".mp4"))
    sc.view_settings.view_transform = "Standard"
    if "preview" in sys.argv:
        sc.render.image_settings.file_format = "JPEG"
        for i in [0,2,7,10]:
            key = clips[i]["id"]
            hit = next(t for t,k,c in events if k==key and c==("boom" if i==10 else "fire1"))
            sc.frame_set(hit+4)
            sc.render.filepath = str(out/f"preview{i}.jpg")
            bpy.ops.render.render(write_still=True)
        return
    bpy.ops.render.render(animation=True)
    # Сохраняем формат из четырёх полей и все события, включая гильзы и падение магазина.
    report={"fps":fps,"frames":len(files),"seconds":len(files)/fps,"silent":True,"frameBase":0,
            "events":[[t,key,cue,0] for t,key,cue in sorted(events,key=lambda e:e[0])]}
    (out/(tag+"-sync.json")).write_text(json.dumps(report,indent=2),encoding="utf-8")
    print(tag,report["seconds"],len(events),"events")


if __name__=="__main__":
    if "full" not in sys.argv: assemble(True)
    if "short" not in sys.argv: assemble(False)
