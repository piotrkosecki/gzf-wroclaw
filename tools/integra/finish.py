"""Write PNG previews or mux a complete tour from the 16 separate takes."""
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / ".tools/integra"
OUTPUT = ROOT / "builds/integra"
CREDIT = "GZF: Wrocław · Dane mapy © OpenStreetMap contributors, ODbL 1.0"
SHOTS = json.loads((WORK / "cameras.json").read_text())


def encode(*args):
    subprocess.run(["ffmpeg", "-nostdin", "-y", "-v", "error", *args], check=True)


def finish(mode, selected):
    names = {shot["id"] for shot in SHOTS}
    if set(selected) - names:
        sys.exit(f"Unknown shot. Options: {sorted(names)}")
    OUTPUT.mkdir(parents=True, exist_ok=True)
    listing = ["ffconcat version 1.0"]
    for shot in SHOTS:
        name = shot["id"]
        if selected and name not in selected:
            continue
        if mode == "proof":
            source = WORK / "proof" / (name + ".rgba")
            if source.stat().st_size != 1920 * 1080 * 4:
                sys.exit(f"Invalid frame: {source}")
            encode("-f", "rawvideo", "-s", "1920x1080", "-pix_fmt", "rgba", "-i", source,
                   "-frames:v", "1", "-metadata", "comment=" + CREDIT, OUTPUT / (name + ".png"))
            continue
        clip = WORK / "clips" / (name + ".mkv")
        data = subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "v:0", "-count_packets",
                                        "-show_entries", "stream=nb_read_packets,width,height,avg_frame_rate",
                                        "-of", "json", clip])
        stream = json.loads(data)["streams"][0]
        n = len(shot["poses"])
        if (stream["width"], stream["height"], stream["avg_frame_rate"], int(stream["nb_read_packets"])) != (1920, 1080, "60/1", n):
            sys.exit(f"Unexpected video parameters: {name}")
        listing.extend([f"file 'clips/{name}.mkv'", f"duration {n / 60:.6f}"])
    if mode == "record":
        cuts = WORK / "cuts.txt"
        cuts.write_text("\n".join(listing) + "\n")
        filename = "selection.mp4" if selected else "GZF-Wroclaw-Integra-v3.mp4"
        encode("-f", "concat", "-safe", "1", "-i", cuts, "-vf", "settb=1/60,setpts=N,setsar=1",
               "-r", "60", "-c:v", "libx264", "-crf", "17", "-preset", "fast", "-pix_fmt", "yuv420p",
               "-colorspace", "bt709", "-color_trc", "bt709", "-color_primaries", "bt709",
               "-metadata", "comment=" + CREDIT, "-movflags", "+faststart", OUTPUT / filename)
    print("Output:", OUTPUT)


if __name__ == "__main__":
    finish(sys.argv[1], sys.argv[2:])
