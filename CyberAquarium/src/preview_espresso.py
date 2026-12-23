"""Replay the device's 320x240 realistic aquarium on a desktop.

Install Pillow, lupa and (for MP4) imageio-ffmpeg. For example:
    python preview_espresso.py tank.mp4 --slots 16,2,10,3,4 --skip 5 --seconds 12
    python preview_espresso.py frame.png --skip 7.5
    python preview_espresso.py  # interactive window (requires Tk)

Runs the packaged Lua physics, pose loader and drawing order. Pillow stands
in for LVGL, so arc coverage, transforms and alpha rounding can differ.
"""
import argparse
import zlib
from array import array
from pathlib import Path

from lupa.lua53 import LuaRuntime
from PIL import Image, ImageDraw

FPS = 30
PACKAGE = Path(__file__).resolve().parents[1] / "package"


def rgba(color, opacity):
    return (*color.to_bytes(3, "big"), opacity)


class Canvas:
    def __init__(self):
        self.screen = Image.new("RGB", (320, 240))
        self.draw = ImageDraw.Draw(self.screen, "RGBA")
        self.images = {}

    def handle(self, image):
        index = len(self.images) + 1
        self.images[index] = image
        return index

    @staticmethod
    def keyed(image):
        image.putalpha(image.convert("L").point(lambda v: 255 if v else 0))
        return image

    def load(self, path):
        with Image.open(path.decode()) as image:
            return self.handle(self.keyed(image.convert("RGB")))

    def blit(self, tile, x, y, w, h, data, options):
        if options.byte_order == b"be":
            words = array("H",data)
            words.byteswap()
            data = words.tobytes()
        image = Image.frombytes("RGB", (int(w), int(h)), data, "raw", "BGR;16")
        self.images[tile] = self.keyed(image)

    def image(self, canvas, x, y, source, options=None):
        sprite = self.images[source.handle]
        if options and options.zoom:
            pivot = options.pivot
            scale = options.zoom / 256
            x += round(pivot.x * (1 - scale))
            y += round(pivot.y * (1 - scale))
            size = tuple(round(n * scale) for n in sprite.size)
            sprite = sprite.resize(size, Image.Resampling.BILINEAR if options.antialias else Image.Resampling.NEAREST)
        self.screen.paste(sprite, (x, y), sprite)

    def fill(self, canvas, color, opacity):
        self.draw.rectangle((0, 0, 319, 239), rgba(color, opacity))

    def line(self, canvas, x1, y1, x2, y2, color, opacity, width):
        self.draw.line((x1, y1, x2, y2), rgba(color, opacity), width)

    def arc(self, canvas, x, y, radius, start, end, color, opacity, width):
        self.draw.arc((x - radius, y - radius, x + radius, y + radius),
                      start, end, rgba(color, opacity), width)


def scene_renderer(package, config, seed, feed):
    canvas = Canvas()
    lua = LuaRuntime(encoding=None)
    lua.globals().zlib = lua.table_from({b"inflate": zlib.decompress})
    render = lua.execute(b"""
        local dir, canvas, overrides, seed = ...
        file = { open = function(path) return io.open(path, "rb") end }
        function file.getcontents(path)
            local fd=assert(io.open(path, "rb"))
            local data=fd:read("*a")
            fd:close()
            return data
        end
        local function noop() end
        lv_scr_act, lv_obj_add_flag, lv_obj_del = noop, noop, noop
        lv_canvas_frame_begin, lv_canvas_frame_end = noop, noop
        lv_canvas_create = function() return canvas.handle(nil) end
        lv_canvas_blit_rgb565 = canvas.blit
        lv_snapshot_take = function(tile) return canvas.handle(canvas.images[tile]) end
        lv_img_load_bmp565 = canvas.load
        lv_canvas_fill_bg, lv_canvas_draw_img = canvas.fill, canvas.image
        lv_canvas_draw_line, lv_canvas_draw_arc = canvas.line, canvas.arc
        math.randomseed(seed)
        local A = dofile(dir.."/aquarium.lua")
        local c = A.defaults
        c.style = 2
        for k,v in pairs(overrides) do c[k] = v end
        assert(A.valid(c), "Invalid aquarium configuration")
        local reef = dofile(dir.."/espresso.lua").new(dir)
        local tank = A.new(c, reef)
        return function(now, dt, feed)
            if feed then tank:feed(now, "manual") end
            if now > 0 then tank:step(now, dt, dt) end
            local ok, why = reef:prepare_frame(tank, now == 0)
            if not ok then error(why.error.." "..why.asset) end
            reef:draw(0, tank)
        end
    """, package.as_posix().encode(), canvas, lua.table_from(config), seed)
    def advance(i, manual=False):
        render(i / FPS, 1 / FPS, manual or i == feed)
        return canvas.screen.copy()
    return advance


def simulate(package, config, seed, frames, feed):
    advance = scene_renderer(package, config, seed, feed)
    for i in range(frames):
        yield advance(i)


def live(config, seed, scale, baseline):
    import tkinter as tk
    import time
    from PIL import ImageTk

    def stock(bg, slots, counts):
        c = {b"reef_bg": bg, b"reef_density": 0}
        for field, values in (("slot",slots),("count",counts)):
            for i,v in enumerate(values,1):
                c[f"reef_{field}{i}".encode()] = v
        return c

    comparison = stock(5, (16,2,10,3,4), (4,2,2,1,2,1))
    scenes = [
        ("写实鱼缸", PACKAGE, config),
        ("锦鲤 · 斗鱼 · 神仙鱼", PACKAGE, stock(4, (18,19,20,2,16), (4,1,1,1,2,1))),
        ("斑马鱼 · 地图鱼 · 鹦鹉鱼", PACKAGE, stock(2, (22,24,25,10,23), (0,4,1,1,2,2))),
        ("牛角鱼 · 金鱼 · 斗鱼", PACKAGE, stock(6, (16,17,19,21,18), (3,1,1,1,1,1))),
    ]
    if baseline:
        scenes += [("新版 · 相同鱼群", PACKAGE, comparison), ("原版 · 相同鱼群", baseline, comparison)]

    root = tk.Tk()
    scale = scale or max(1,min(3,(root.winfo_screenheight()-155)//240,(root.winfo_screenwidth()-60)//320))
    view = tk.Label(root, bg="black", bd=0)
    view.pack()
    tk.Label(root, text="←  →  换缸      F  投喂      空格  暂停      Esc  退出", bg="#101c25",
             fg="#cee4ef", pady=8, font=("Microsoft YaHei UI",10)).pack(fill="x")
    pos, frame, advance, paused, feed = 0, 0, None, False, False
    deadline = time.perf_counter()

    def switch(delta):
        nonlocal pos, frame, advance, paused, feed
        pos = (pos + delta) % len(scenes)
        name, package, options = scenes[pos]
        root.title(f"赛博鱼缸    {pos+1} / {len(scenes)}    {name}")
        advance = scene_renderer(package, options, seed, None)
        frame = 0
        paused = feed = False

    def key(e):
        nonlocal paused, feed
        if e.keysym == "Escape":
            root.destroy()
        elif e.keysym == "space":
            paused = not paused
        elif e.keysym in ("Left","Right"):
            switch(1 if e.keysym == "Right" else -1)
        elif e.keysym.lower() == "f":
            feed, paused = True, False

    def tick():
        nonlocal deadline, frame, feed
        if not paused:
            image = advance(frame, feed)
            frame += 1
            feed = False
            view.photo = ImageTk.PhotoImage(image.resize((320*scale,240*scale),Image.Resampling.NEAREST))
            view.configure(image=view.photo)
        deadline = max(deadline + 1/FPS, time.perf_counter())
        root.after(max(1,round((deadline-time.perf_counter())*1000)),tick)

    switch(0)
    root.bind("<Key>",key)
    tick()
    root.lift()
    root.attributes("-topmost", True)
    root.after(700, lambda: root.attributes("-topmost", False))
    root.mainloop()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("output", nargs="?", type=Path, help="MP4, PNG or PNG directory. Omit for live preview.")
    parser.add_argument("--baseline", type=Path, help="older package directory to compare in live mode")
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--seconds", type=float, default=12)
    parser.add_argument("--skip", type=float, default=0, help="simulation seconds before recording")
    parser.add_argument("--feed", type=float, help="drop food this many seconds into recording")
    parser.add_argument("--scale", type=int, help="integer pixel scale, default 3 for MP4, 1 for PNG")
    parser.add_argument("--slots", help="five comma-separated fish IDs after the fixed neon group")
    parser.add_argument("--counts", help="six comma-separated counts including the neon group")
    parser.add_argument("--bg", type=int, choices=(0, 2, 3, 4, 5, 6, 7))
    parser.add_argument("--air", type=int, choices=range(4))
    parser.add_argument("--light", type=int, choices=range(3))
    args = parser.parse_args()
    config = {}
    for name in ("bg", "air", "light"):
        value = getattr(args, name)
        if value is not None:
            config[f"reef_{name}".encode()] = value
    for field, values, count in (("slot", args.slots, 5), ("count", args.counts, 6)):
        if values is not None:
            numbers = values.split(",")
            if len(numbers) != count:
                parser.error(f"Expected {count} values for --{field}s")
            for i, value in enumerate(numbers, 1):
                config[f"reef_{field}{i}".encode()] = int(value)
    if args.counts:
        config[b"reef_density"] = 0

    path = args.output
    if path is None:
        return live(config, args.seed, args.scale, args.baseline)
    video = path.suffix.lower() == ".mp4"
    still = path.suffix.lower() == ".png"
    scale = args.scale if args.scale is not None else (3 if video else 1)
    if args.seconds <= 0 or args.skip < 0 or scale < 1:
        parser.error("Use positive --seconds and --scale, and non-negative --skip")
    size = (320 * scale, 240 * scale)
    skip = round(args.skip * FPS)
    count = 1 if still else max(1, round(args.seconds * FPS))
    feed = None if args.feed is None else skip + round(args.feed * FPS)
    (path.parent if video or still else path).mkdir(parents=True, exist_ok=True)
    if video:
        import imageio_ffmpeg
        writer = imageio_ffmpeg.write_frames(str(path), size, fps=FPS, codec="libx264", quality=9)
        writer.send(None)
    try:
        for i, image in enumerate(simulate(PACKAGE, config, args.seed, count + skip, feed), -skip):
            if i < 0:
                continue
            if video and i == 0:
                image.save(path.with_suffix(".png"))
            if scale != 1:
                image = image.resize(size, Image.Resampling.NEAREST)
            if video:
                writer.send(image.tobytes())
            else:
                image.save(path if still else path / f"{i:05d}.png")
    finally:
        if video:
            writer.close()


if __name__ == "__main__":
    main()
