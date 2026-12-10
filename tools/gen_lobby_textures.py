#!/usr/bin/env python3
"""Generates the lobby block textures (16x16 PNGs, stdlib only, deterministic).
    python3 tools/gen_lobby_textures.py
"""
import os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_player_model import png, write

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'mods', 'unchie_lobby', 'textures')
N = 16

def canvas(col): return [[col] * N for _ in range(N)]
def border(px, col):
    for i in range(N):
        px[0][i] = px[N-1][i] = px[i][0] = px[i][N-1] = col
def rect(px, x0, y0, x1, y1, col):
    for y in range(y0, y1):
        for x in range(x0, x1): px[y][x] = col

def tex_wall():
    px = canvas((205, 208, 214, 255)); border(px, (150, 154, 164, 255)); return px
def tex_roof():
    px = canvas((220, 235, 255, 110)); border(px, (160, 190, 230, 170)); return px
def tex_shell():
    px = canvas((170, 25, 25, 255)); border(px, (110, 10, 10, 255))
    for i in range(0, N, 4): px[i][i] = (210, 60, 60, 255)
    return px
def tex_shell_roof():
    px = canvas((200, 40, 40, 95)); border(px, (150, 20, 20, 160)); return px
def tex_lava():
    r = random.Random(7); px = canvas((0, 0, 0, 255))
    for y in range(N):
        for x in range(N):
            t = r.random()
            px[y][x] = (255, int(70 + 140 * t), int(10 + 30 * t), 255) if t > .25 else (190, 30, 0, 255)
    return px
def tex_customize():
    px = canvas((40, 40, 50, 255)); cols = [(235, 64, 52), (255, 160, 40), (250, 230, 60), (80, 200, 90), (60, 140, 240), (160, 90, 230)]
    for i, c in enumerate(cols): rect(px, 2 + (i % 3) * 4, 3 + (i // 3) * 5, 5 + (i % 3) * 4, 7 + (i // 3) * 5, c)
    border(px, (255, 255, 255, 255)); return px
def tex_league():
    px = canvas((200, 160, 40, 255)); border(px, (90, 60, 10, 255))
    star = [(7,3),(8,3),(7,4),(8,4),(5,6),(6,6),(7,6),(8,6),(9,6),(10,6),(6,7),(7,7),(8,7),(9,7),(6,8),(7,8),(8,8),(9,8),(5,9),(6,9),(9,9),(10,9)]
    for x, y in star: px[y][x] = (255, 245, 170, 255)
    rect(px, 4, 11, 12, 13, (90, 60, 10, 255)); return px
def tex_bed():
    px = canvas((60, 110, 200, 255)); border(px, (110, 80, 50, 255)); rect(px, 2, 2, 14, 6, (245, 245, 245, 255)); return px
def tex_sign():
    px = canvas((30, 110, 60, 255)); border(px, (240, 240, 240, 255))
    for i in range(4, 12): px[8][i] = (255, 255, 255, 255)           # shaft
    for k in range(4): px[8 - k][4 + k] = px[8 + k][4 + k] = (255, 255, 255, 255)   # head of a "<-" arrow
    return px

def main():
    for name, fn in [('wall', tex_wall), ('roof', tex_roof), ('shell', tex_shell), ('shell_roof', tex_shell_roof),
                     ('lava', tex_lava), ('customize', tex_customize), ('league', tex_league), ('bed', tex_bed),
                     ('sign', tex_sign)]:
        write(os.path.join(OUT, f'unchie_lobby_{name}.png'), png(N, N, fn()))
    print('ok')

if __name__ == '__main__':
    main()
