"""Steering wheels by style (cabin.py steering), in mm and degrees (cabin.py MM to grid): each car's real wheel off
photos and owner's-manual figures (temp/refs-1206/wheels/README-A.md, README-B.md and their annotated images; the
numbers temp/refs-1206/wheels/plan/oracle-plan.md). A car picks one with STEERING (cars/<car>.py, default "model3").

Wheel frame: x the car's right, y up the wheel's face, z to the driver, the grip's centre line at z 0 (cabin.py tilts
it 70 deg back at DASH wheel, the hub).
  rim (a, b, rc): the grip's closed centre line, a rounded rectangle of half width a, half height b, corner radius rc
      (a = b = rc: a circle); or grips [(x, y), ...]: an open right-hand grip through those points (mirrored to the
      left; the yoke)
  grip (w, t): the grip's section, an ellipse w across (in the face) and t thick (along z)
  parts [part(...)]: tapered rounded boxes; discs [(r, h, cell, at, n)]: n-sided discs along z
  shroud: a part round the column behind the hub (None: none; the Semi's is on its dash)
  detail: what only the detail model (Viewpoint) adds: parts, discs and rollers [(r, h, at)]: scroll wheels along x,
      mirrored to -x
  cells: wheel / console / vent / chrome as they are; metal: the coarse cabin's bed_rim, the detail's chrome; white:
      silver / chrome. rim_cell, column_cell: default wheel; a white rim is two-tone in the detail model (its outer
      half white). The coarse grips stay one cell, wheel even on a white rim (the Rocket's): seat_head.py measures
      closed parts by cell, and the Rocket's seats are silver."""


def part(size, r, cell, at, spin=0.0, taper=0.0, mirror=False):
    """size (w, l, t), edge radius r, centre at; its +y turned to the clock angle spin (0 = 12 o'clock, 90 = the right),
    its +y end's width x (1 - taper) (negative: wider); mirror: a copy at -x turned to -spin"""
    return size, r, cell, at, spin, taper, mirror


def tesla(y):
    """the TESLA lettering across the airbag cover: five dark blocks at y on its face (z 1.5)"""
    return [part((9, 8, 14.5), 1.5, "vent", (x, y, 1.5)) for x in (-28, -14, 0, 14, 28)]


STYLES = {
    # Model 3 / Y / Y L (2024 Highland and on): a round 360 mm rim, the inverted trapezoid airbag cover, two button
    # spokes with the scroll wheels, the silver V under the hub, the indicator stalk's place on the left
    "model3": dict(
        rim=(163.5, 163.5, 163.5), grip=(33, 39),
        parts=[part((130, 120, 55), 14, "wheel", (0, -5, -26), 180, 0.354),
               part((41, 109, 25), 8, "wheel", (104, 18, -15), 80, -0.244, True),
               part((15.5, 95, 12), 4, "metal", (29, -104, -8), 194.3, 0.32, True),
               part((45, 10, 12), 4, "metal", (0, -150, -8))],
        shroud=part((110, 97, 97), 20, "wheel", (0, -5, -102)),
        detail=dict(rollers=[(8, 14, (102, 28, 3))],
                    parts=tesla(32) + [part((14, 115, 14), 6, "wheel", (-105.5, 27, -90), -74.9)])),
    # Plaid S / X (2021-2026 refresh, the round wheel of the base configuration, not the yoke option): a 370 mm rim a
    # touch squarer at the corners, the solid trapezoid at 6 o'clock with its silver U
    "plaid": dict(
        rim=(168.5, 168.5, 140), grip=(33, 40),
        parts=[part((126, 113, 55), 14, "wheel", (0, -1.5, -26.5), 180, 0.325),
               part((45, 116, 25), 8, "wheel", (107.7, 7.5, -15), 86, -0.11, True),
               part((113, 141, 20), 8, "wheel", (0, -85.5, -14), 180, 0.54)],
        shroud=part((120, 104, 64), 20, "wheel", (0, -5, -86)),
        detail=dict(rollers=[(8, 14, (105, 11, 3))],
                    parts=tesla(25) + [part((4, 138, 14.5), 1.5, "chrome", (41.25, -82.5, -4), 192.7, 0, True),
                                       part((52, 4, 14.5), 1.5, "chrome", (0, -147, -4))])),
    # Cybertruck: the 308 x 255 squircle, wide button spokes, the silver U under the hub, the truck's silhouette
    "squircle": dict(
        rim=(140.5, 114, 41.5), grip=(27, 38),
        parts=[part((123, 115, 55), 14, "wheel", (0, -8, -22.5), 180, 0.31),
               part((64, 93, 25), 8, "wheel", (92.5, 19.6, -12), 78, 0.34, True),
               part((10, 42, 12), 3, "metal", (23, -83, -8), 180, 0, True),
               part((56, 10, 12), 3, "metal", (0, -102, -8))],
        shroud=part((110, 110, 80), 20, "wheel", (0, -5, -90)),
        detail=dict(rollers=[(8, 14, (80, 21, 3))],
                    parts=[part((9, 41, 14.5), 1.5, "vent", (0, 15, 5), 90, 0.6)])),
    # Roadster 2.5 Sport (MOMO, 320 mm): a silver ring round the black pad, three silver spokes (3, 9, 6 o'clock), the
    # crest, two stalks
    "momo": dict(
        rim=(144, 144, 144), grip=(32, 35),
        discs=[(71, 30, "metal", (0, 0, -7), 16), (56.5, 34, "wheel", (0, 0, -4), 16)],
        parts=[part((51, 86, 10), 3, "metal", (102.8, 6.6, -12), 86.3, 0.353, True),
               part((41, 86, 10), 3, "metal", (0, -103, -12), 180, 0.39)],
        shroud=part((110, 130, 100), 25, "wheel", (0, -10, -72)),
        detail=dict(discs=[(18, 14.5, "chrome", (0, 0, 13), 16)],
                    parts=[part((12, 110, 12), 5, "wheel", (97.5, 12, -65), 81.9, 0, True)])),
    # Roadster Rocket (2026-10-16 tesla.com: "Yoke is designed specifically for steer by wire"): a white frame open at
    # the top, dark grips, the hexagonal hub; 370 mm wide as the S / X yoke [INFERENCE: no published size]
    "yoke": dict(
        grips=[(100, 68), (125, 66), (155, 40), (167, 0), (155, -42), (122, -68)], grip=(36, 38), rim_cell="white",
        column_cell="metal", shroud=None,
        discs=[(61, 50, "console", (0, 0, 0), 6)],
        parts=[part((40, 112, 22), 6, "wheel", (111, 0, -5), 90, 0, True),
               part((12, 80, 12), 4, "wheel", (67.5, 58.5, -8), 77.2, 0, True),
               part((19, 102, 16), 5, "white", (73.5, -60, -5), 99.4, 0, True)],
        detail=dict(rollers=[(8, 14, (100, 0, 11))],
                    parts=[part((40, 22, 6), 2, "chrome", (125, y, -28), 0, 0, True) for y in (32, -32)]
                    + [part((30, 6, 14.5), 1.5, "wheel", (0, 18, 25)), part((6, 26, 14.5), 1.5, "wheel", (0, 4, 25))])),
}
# the Semi: Model 3's wheel (ERG 2026 p.6) on a column out of the dash's own shroud (cars/semi.py DASH parts), the
# stalk on the right
STYLES["semi"] = dict(STYLES["model3"], shroud=None,
                      detail=dict(STYLES["model3"]["detail"], parts=tesla(32) + [
                          part((14, 115, 14), 6, "wheel", (83.5, 27, -90), 74.9)]))
