from pathlib import Path
import cairosvg

source = Path("assets/hum_live_launcher.svg")
target = Path("assets/hum_live_launcher.png")
target.parent.mkdir(parents=True, exist_ok=True)
cairosvg.svg2png(url=str(source), write_to=str(target), output_width=1024, output_height=1024)
print(f"Generated {target} (1024x1024)")
