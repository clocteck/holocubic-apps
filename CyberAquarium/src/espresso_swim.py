"""Bake a bent, textured fish body in orthographic projection for the RGB565 panel."""
import math
import numpy as np
from PIL import Image, ImageOps


# Max half-thickness as a fraction of length, axial height, half-height of
# the trunk, end of the flexible spine, maximum tail angle in radians.
SHAPE = {
    "NEON":       (.092, .51, .28, .73, .76),
    "GUPPY1":     (.09,  .46, .17, .67, .85),
    "SHRIMP":     (.055, .5,  .24, .35, .37),
    "PUFFER":     (.155, .5,  .32, .36, .84),
    "COWFISH":    (.153, .52, .32, .32, .95),
    "ORANDA":     (.207, .55, .25, .46, .83),
    "KOI":        (.11,  .52, .33, .82, .88),
    "BETTA":      (.108, .45, .15, .64, .87),
    "ANGEL":      (.098, .44, .23, .42, .62),
    "DISCUS":     (.104, .50, .39, .38, .68),
    "ZEBRA":      (.077, .49, .27, .76, .81),
    "DALMATIAN":  (.145, .48, .29, .56, .81),
    "OSCAR":      (.155, .49, .34, .52, .78),
    "PARROT":     (.185, .49, .35, .48, .75),
}


def bake(art, name, w, h, *, front_view):
    # Sample the skin more densely than the depth buffer. Coordinates u,v
    # run tail to snout and back to belly. Lengths are in display pixels.
    radius, axis, height, hinge, amplitude = SHAPE.get(name, (.12, .5, .30, .63, .8))
    samples, scale = 8, 3
    clearance = 7 if name in ("GUPPY1", "ORANDA", "BETTA", "MOLLY") else 4
    skin = ImageOps.contain(art, ((w-4)*samples, (h-clearance)*samples), Image.Resampling.LANCZOS)
    length, span = skin.width/samples, skin.height/samples
    texture = np.asarray(skin)
    row, col = np.nonzero(texture[:, :, 3] >= 36)
    colors = texture[row, col]
    s = (np.arange(skin.width)+.5)/skin.width
    u, v = s[col], (row+.5)/skin.height
    # Elliptical cross-sections taper into flat dorsal, ventral and caudal
    # fins. Both flanks carry scales, so the far eye emerges during yaw.
    trunk = 1 - ((u-.637)/.363)**2 - ((v-axis)/height)**2
    girth = length*radius*np.sqrt(np.clip(trunk, 0, 1))
    skirt = np.clip((np.abs(v-axis)-height*.7)*4, 0, 1)
    flex = np.maximum(0, 1-s/hinge)
    canvas_w, canvas_h = w*scale, h*scale
    pivot = int(.62*skin.width)
    flowing = name in ("ORANDA", "BETTA", "GUPPY1", "ANGEL")
    # Fanned fins wrap behind the body, leaving their pleated edges visible
    # from the front instead of collapsing to a line.
    folds = np.abs(np.sin(6*u+4*v))*(1-u)
    fin = length*(.18 if flowing else .065)*folds

    def pose(phase, yaw=0):
        # Integrate tangent angles from the rigid shoulder to the tail.
        # A travelling lateral wave shortens the projected tail twice per
        # beat. The elevated camera also sees some of its depth as lift.
        swing = amplitude*flex**1.12*np.sin(phase+3.6*s)
        if yaw:
            swing = -.42*flex*math.sin(2*yaw)
        theta = yaw+swing
        x, z = np.cumsum(np.cos(theta))/samples, np.cumsum(np.sin(theta))/samples
        x -= x[pivot]-.12*length*math.cos(yaw)
        z -= z[pivot]
        bend = z[col]-length*(u-.62)*math.sin(yaw)
        ripple = np.sin(phase+4*u-3*np.abs(v-axis))
        flutter = skirt*ripple*(1.9 if flowing else .65)*math.cos(yaw)
        center_x = x[col]+flutter*.74
        center_y = (v-.5)*span+.31*bend+flutter*(v-axis)*1.6
        shade = 1+.12*np.sin(swing[col])+.09*skirt*ripple
        # Resolve self-occlusion at oblique headings before downsampling.
        buffer = np.full(canvas_w*canvas_h, -np.inf)
        pixels = np.zeros((canvas_w*canvas_h, 4), dtype=np.uint8)
        for side in ((1,-1) if yaw else (1,)):
            breadth = np.maximum(girth, fin) if yaw>1.5 else girth
            px = center_x-side*breadth*np.sin(theta[col])
            depth = z[col]+side*girth*np.cos(theta[col])
            ix = np.floor((px+w/2)*scale).astype(int)
            iy = np.floor((center_y+h/2)*scale).astype(int)
            valid = (ix>=0) & (ix<canvas_w) & (iy>=0) & (iy<canvas_h)
            key = (iy*canvas_w+ix)[valid]
            np.maximum.at(buffer, key, depth[valid])
            visible = buffer[key] == depth[valid]
            idx = np.flatnonzero(valid)[visible]
            ink = colors[idx].copy()
            ink[:, :3] = np.clip(ink[:, :3]*shade[idx,None], 0, 255)
            pixels[key[visible]] = ink
        tile = Image.fromarray(pixels.reshape(canvas_h,canvas_w,4))
        return tile.resize((w,h),Image.Resampling.LANCZOS)

    headings = (40, 68, 90) if front_view else (40, 68)
    return ([pose(i*math.tau/13) for i in range(13)] +
            [pose(0, math.radians(angle)) for angle in headings])
