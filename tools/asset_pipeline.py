# -*- coding: utf-8 -*-
"""大蓝海海图素材加工流水线：去水印 / 抠图 / 压缩 → assets/islands/*.webp"""
import os
from PIL import Image, ImageDraw, ImageChops, ImageFilter

SRC = r'D:\大蓝海创业\新版岛屿页面'
DST = r'D:\WorkBuddyProject\2026-07-24-00-36-22dalanhai\dalanhai-app\assets\islands'
os.makedirs(DST, exist_ok=True)
SENTINEL = (255, 0, 255, 255)  # 必须 4 元组：RGBA 图上 3 元组会异常且被吞

def edge_seeds(w, h):
    return [(1,1),(w-2,1),(1,h-2),(w-2,h-2),(w//2,1),(w//2,h-2),(1,h//2),(w-2,h//2)]

def key_background(im, thresh):
    """边缘 flood-fill 抠底（白底/棋盘格通用），返回 RGBA"""
    im = im.convert('RGBA')
    w, h = im.size
    for seed in edge_seeds(w, h):
        ImageDraw.floodfill(im, seed, SENTINEL, thresh=thresh)
    rgb = im.convert('RGB')
    # 与哨兵色逐通道差值取最大 → 背景掩码
    diff = ImageChops.difference(rgb, Image.new('RGB', im.size, SENTINEL[:3]))
    r, g, b = diff.split()
    m = ImageChops.lighter(ImageChops.lighter(r, g), b)
    bg = m.point(lambda v: 255 if v == 0 else 0)  # 背景=255
    a = im.split()[3]
    a = ImageChops.multiply(a, bg.point(lambda v: 0 if v == 255 else 255))
    # MinFilter 蚀掉 1px 白边
    a = a.filter(ImageFilter.MinFilter(3))
    im.putalpha(a)
    return im

def clear_rect(im, x0, y0, x1, y1):
    """区域内 alpha 清零（去烘焙水印）"""
    a = im.split()[3].copy()
    d = ImageDraw.Draw(a)
    d.rectangle([x0, y0, x1, y1], fill=0)
    im.putalpha(a)
    return im

def crop_content(im, pad=10):
    a = im.split()[3].point(lambda v: 255 if v > 8 else 0)
    bbox = a.getbbox()
    if not bbox:
        return im
    x0, y0, x1, y1 = bbox
    x0 = max(0, x0 - pad); y0 = max(0, y0 - pad)
    x1 = min(im.width, x1 + pad); y1 = min(im.height, y1 + pad)
    return im.crop((x0, y0, x1, y1))

def save_webp(im, name, max_dim=640, q=82):
    w, h = im.size
    s = max_dim / max(w, h)
    if s < 1:
        im = im.resize((int(w * s), int(h * s)), Image.LANCZOS)
    out = os.path.join(DST, name)
    im.save(out, 'WEBP', quality=q, method=6)
    print(f'{name}: {im.size[0]}x{im.size[1]} {os.path.getsize(out)//1024}KB')

JOBS = [
    # (源文件, 输出名, 模式, thresh, 是否清除右下水印区)
    ('清心岛.png',        'isle_qingxin.webp',  'key', 30, False),
    ('戒烟岛.png',        'isle_jieyan.webp',   'bbox', 0, False),
    ('健身岛.png',        'isle_jianshen.webp', 'bbox', 0, False),
    ('早睡岛.png',        'isle_zaoshui.webp',  'bbox', 0, False),
    ('兴趣群岛 · 透明 PNG.png', 'cluster_interest.webp', 'bbox', 0, False),
    ('学习群岛.png',      'cluster_learning.webp', 'bbox', 0, True),
    ('形象提升群岛.png',  'cluster_image.webp', 'key', 30, False),
    ('情感避坑灯塔.png',  'lighthouse.webp',    'bbox', 0, False),
    ('冷灰远景 · 透明 PNG.png', 'ghost_island.webp', 'bbox', 0, False),
]

for src, out, mode, thresh, clear_wm in JOBS:
    p = os.path.join(SRC, src)
    im = Image.open(p).convert('RGBA')
    if mode == 'key':
        im = key_background(im, thresh)
    if clear_wm:
        w, h = im.size
        im = clear_rect(im, int(w*0.78), int(h*0.90), w, h)
    im = crop_content(im)
    max_dim = 720 if out.startswith('cluster') or out.startswith('lighthouse') else 640
    if out == 'ghost_island.webp':
        max_dim = 560
    save_webp(im, out, max_dim)

# 底图：压缩不缩太小（保留 1344 宽，q78）
base = Image.open(os.path.join(SRC, '无字无岛底图.png')).convert('RGB')
out = os.path.join(DST, 'chart_base.webp')
base.save(out, 'WEBP', quality=78, method=6)
print(f'chart_base.webp: {base.size[0]}x{base.size[1]} {os.path.getsize(out)//1024}KB')

# 验收拼图：深蓝底合成预览
names = ['isle_qingxin.webp','isle_jieyan.webp','isle_jianshen.webp','isle_zaoshui.webp',
         'cluster_interest.webp','cluster_learning.webp','cluster_image.webp','lighthouse.webp','ghost_island.webp']
cell = 300
sheet = Image.new('RGB', (cell*3, cell*3), (6, 26, 46))
for i, n in enumerate(names):
    im = Image.open(os.path.join(DST, n)).convert('RGBA')
    s = (cell-30) / max(im.size)
    im = im.resize((int(im.size[0]*s), int(im.size[1]*s)), Image.LANCZOS)
    x = (i % 3)*cell + (cell-im.size[0])//2
    y = (i // 3)*cell + (cell-im.size[1])//2
    sheet.paste(im, (x, y), im)
sheet.save(r'D:\WorkBuddyProject\2026-07-24-00-36-22dalanhai\dalanhai-app\design\chart-concept-v1\_asset_check.png')
print('contact sheet saved')
