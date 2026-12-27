#!/usr/bin/env python3
"""Foggy Cliff's colour scheme for the desktop: make-colors.py OUTFILE"""
import sys
sets = {  # background, alternate background, text
 "Button": ("35,30,66", "52,45,96", "232,230,250"), "Complementary": ("18,15,38", "35,30,66", "232,230,250"),
 "Header": ("20,17,42", "28,24,56", "232,230,250"), "Selection": ("112,82,226", "88,63,190", "255,255,255"),
 "Tooltip": ("27,23,54", "40,35,76", "232,230,250"), "View": ("14,12,30", "20,17,42", "228,226,247"), "Window": ("24,20,48", "35,30,66", "232,230,250")}
o = ["[ColorEffects:Disabled]", "Color=40,36,66", "ColorAmount=0", "ColorEffect=0", "ContrastAmount=0.65", "ContrastEffect=1", "IntensityAmount=0.1", "IntensityEffect=2", "",
     "[ColorEffects:Inactive]", "ChangeSelectionColor=true", "Color=84,78,120", "ColorAmount=0.025", "ColorEffect=2", "ContrastAmount=0.1", "ContrastEffect=2", "Enable=false", "IntensityAmount=0", "IntensityEffect=0", ""]
for n, (bg, alt, fg) in sets.items():
    sel = n == "Selection"
    o += [f"[Colors:{n}]", f"BackgroundAlternate={alt}", f"BackgroundNormal={bg}", "DecorationFocus=139,104,246", "DecorationHover=167,139,250",
          "ForegroundActive=" + ("255,255,255" if sel else "183,160,255"), "ForegroundInactive=" + ("222,214,255" if sel else "163,157,197"), "ForegroundLink=" + ("230,222,255" if sel else "167,139,250"),
          "ForegroundNegative=240,98,128", "ForegroundNeutral=236,176,96", f"ForegroundNormal={fg}", "ForegroundPositive=112,214,166", "ForegroundVisited=" + ("214,204,250" if sel else "140,124,196"), ""]
o += ["[General]", "ColorScheme=FoggyCliff", "Name=Foggy Cliff", "shadeSortColumn=true", "", "[KDE]", "contrast=4", "",
      "[WM]", "activeBackground=20,17,42", "activeBlend=232,230,250", "activeForeground=232,230,250", "inactiveBackground=24,20,48", "inactiveBlend=84,78,120", "inactiveForeground=140,134,176", ""]
open(sys.argv[1], "w").write("\n".join(o))
