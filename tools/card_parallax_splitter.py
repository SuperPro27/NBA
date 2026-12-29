#!/usr/bin/env python3
"""CCG 卡牌分层视差拆图与规范打包工具。

严格遵循《docs/卡牌分层视差制作规范.md》：
1. 统一整卡左上角原点与归一化 window 坐标 [left, top, right, bottom]。
2. background.png / subject.png / foreground.png 共用同一扩展裁切框：
   在 window 四边各自外扩该轴尺寸的 12.5%（总宽高为 window 的 125%），像素严格对齐。
3. subject.png / foreground.png 输出直通 Alpha (Straight RGBA) PNG，支持边缘去杂色。
4. background.png 擦除主体轮廓/描边/投影并补绘连续不透明画面（支持 OpenCV / Gemini）。
5. print_mask.png 与原始整卡同尺寸同原点：
   R=保护区(255/0), G=印刷边缘平滑衰减(255->0), B=0, A=255。
6. 支持两种模式：
   - split: 从单张整卡 PNG 自动/半自动拆图并输出规范目录；
   - pack:  将外部工具（如 langcore-live2d-studio / PS / Krita）拆好的整卡尺寸图层
            按 125% 规范统一裁切、校验 0° 叠图误差并打包到 Godot 资产目录。
"""

from __future__ import annotations

import argparse
import io
import json
import math
import os
import sys
from pathlib import Path
from typing import Any, Iterable, Sequence

try:
    import numpy as np
    from PIL import Image, ImageChops, ImageDraw, ImageFilter
except ImportError as exc:
    print(
        f"[ERROR] 缺少基础图像处理库 ({exc})。\n"
        "请先安装依赖：py -3 -m pip install -r tools/requirements-parallax.txt",
        file=sys.stderr,
    )
    sys.exit(2)

try:
    import cv2  # type: ignore
    HAS_CV2 = True
except ImportError:
    HAS_CV2 = False

try:
    import rembg  # type: ignore
    HAS_REMBG = True
except ImportError:
    HAS_REMBG = False

try:
    from google import genai  # type: ignore
    from google.genai import types as genai_types  # type: ignore
    HAS_GENAI = True
except ImportError:
    HAS_GENAI = False


# 与 godot/game/cards/full_art_parallax_sample.gd 中 PAINT_WINDOW 一致
FULL_ART_WINDOW = (0.028, 0.025, 0.972, 0.972)
CLASSIC_WINDOW = (0.084, 0.101, 0.916, 0.471)
PAD_RATIO = 0.125


def find_workspace_root(start: Path | None = None) -> Path:
    """从当前脚本向上查找包含 godot/project.godot 的工作区根目录。"""
    cursor = (start or Path(__file__).resolve()).parent
    for candidate in (cursor, *cursor.parents):
        if (candidate / "godot" / "project.godot").is_file():
            return candidate
    return Path(__file__).resolve().parent.parent


def parse_rect4(text: str) -> tuple[float, float, float, float]:
    """解析逗号分隔的 4 元归一化矩形 left,top,right,bottom。"""
    parts = [float(x.strip()) for x in text.split(",")]
    if len(parts) != 4:
        raise argparse.ArgumentTypeError(f"矩形需要 4 个浮点数，实际得到: {text}")
    l, t, r, b = parts
    if not (0.0 <= l < r <= 1.0 and 0.0 <= t < b <= 1.0):
        raise argparse.ArgumentTypeError(f"矩形坐标超出 [0,1] 或顺序无效: {parts}")
    return (l, t, r, b)


def compute_padded_crop_box(
    card_size: tuple[int, int],
    window_norm: Sequence[float],
    pad_ratio: float = PAD_RATIO,
) -> tuple[tuple[int, int, int, int], tuple[int, int, int, int]]:
    """计算视差画幅像素框及 125% 外扩裁切框 (x0, y0, x1, y1)。

    返回:
        win_box: 整卡像素坐标下的视差画幅 (x0, y0, x1, y1)
        pad_box: 整卡像素坐标下的 125% 外扩框 (x0, y0, x1, y1)，可能包含负坐标或超出整卡宽高
    """
    w, h = card_size
    wl = int(round(window_norm[0] * w))
    wt = int(round(window_norm[1] * h))
    wr = int(round(window_norm[2] * w))
    wb = int(round(window_norm[3] * h))
    win_w = max(1, wr - wl)
    win_h = max(1, wb - wt)
    pad_x = int(round(win_w * pad_ratio))
    pad_y = int(round(win_h * pad_ratio))
    return (wl, wt, wr, wb), (wl - pad_x, wt - pad_y, wr + pad_x, wb + pad_y)


def crop_with_padding(
    img: Image.Image,
    pad_box: tuple[int, int, int, int],
    fill_rgba: tuple[int, int, int, int] = (0, 0, 0, 0),
    edge_extend: bool = False,
) -> Image.Image:
    """将整卡坐标系图像精确裁切并贴到 125% 外扩画布上，保持像素对齐。"""
    px0, py0, px1, py1 = pad_box
    out_w = px1 - px0
    out_h = py1 - py0
    rgba = img.convert("RGBA")

    if edge_extend:
        arr = np.array(rgba, dtype=np.uint8)
        src_h, src_w = arr.shape[:2]
        # 计算源图坐标映射，超出部分先用边缘像素镜像/夹紧填充，后续由 inpaint 进一步融合
        ys = np.arange(py0, py1)
        xs = np.arange(px0, px1)
        ys_clamped = np.clip(ys, 0, src_h - 1)
        xs_clamped = np.clip(xs, 0, src_w - 1)
        out_arr = arr[np.ix_(ys_clamped, xs_clamped)]
        return Image.fromarray(out_arr, mode="RGBA")

    canvas = Image.new("RGBA", (out_w, out_h), fill_rgba)
    src_x0 = max(0, px0)
    src_y0 = max(0, py0)
    src_x1 = min(rgba.width, px1)
    src_y1 = min(rgba.height, py1)
    if src_x1 > src_x0 and src_y1 > src_y0:
        patch = rgba.crop((src_x0, src_y0, src_x1, src_y1))
        canvas.paste(patch, (src_x0 - px0, src_y0 - py0))
    return canvas


def build_print_mask(
    card_rgba: Image.Image,
    regions_norm: Iterable[Sequence[float]] | None = None,
    custom_mask_path: Path | None = None,
    auto_text: bool = False,
    feather_px: int = 8,
) -> Image.Image | None:
    """按规范生成与整卡同尺寸的 print_mask.png (R=保护区, G=边缘衰减, B=0, A=255)。"""
    w, h = card_rgba.size
    mask_r = np.zeros((h, w), dtype=np.uint8)
    has_any = False

    if custom_mask_path is not None:
        m = Image.open(custom_mask_path)
        if m.size != (w, h):
            m = m.resize((w, h), Image.Resampling.BILINEAR)
        arr = np.array(m.convert("RGBA"), dtype=np.uint8)
        # 优先读取 R 通道；若为纯白图或灰度图同样适用
        mask_r = np.maximum(mask_r, np.where(arr[:, :, 0] >= 128, 255, 0).astype(np.uint8))
        has_any = True

    if regions_norm:
        for reg in regions_norm:
            x0 = max(0, min(w, int(round(reg[0] * w))))
            y0 = max(0, min(h, int(round(reg[1] * h))))
            x1 = max(0, min(w, int(round(reg[2] * w))))
            y1 = max(0, min(h, int(round(reg[3] * h))))
            if x1 > x0 and y1 > y0:
                mask_r[y0:y1, x0:x1] = 255
                has_any = True

    if auto_text:
        auto_r = _detect_card_print_regions(card_rgba)
        mask_r = np.maximum(mask_r, auto_r)
        has_any = True

    if not has_any:
        return None

    # 计算 G 通道：从保护区 (255) 向外平滑过渡至 0
    if feather_px > 0:
        if HAS_CV2:
            inv = (mask_r == 0).astype(np.uint8)
            dist = cv2.distanceTransform(inv, cv2.DIST_L2, 3)
            falloff = np.clip(1.0 - dist / float(feather_px), 0.0, 1.0)
            # 平滑 S 曲线衰减
            falloff = falloff * falloff * (3.0 - 2.0 * falloff)
            mask_g = np.clip(np.round(falloff * 255.0), 0, 255).astype(np.uint8)
        else:
            pil_r = Image.fromarray(mask_r, mode="L")
            dilated = pil_r.filter(ImageFilter.MaxFilter(size=max(3, (feather_px // 2) * 2 + 1)))
            blurred = dilated.filter(ImageFilter.GaussianBlur(radius=max(1.0, feather_px * 0.45)))
            mask_g = np.maximum(mask_r, np.array(blurred, dtype=np.uint8))
    else:
        mask_g = mask_r.copy()

    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[:, :, 0] = mask_r
    out[:, :, 1] = mask_g
    out[:, :, 2] = 0
    out[:, :, 3] = 255
    return Image.fromarray(out, mode="RGBA")


def _detect_card_print_regions(card_rgba: Image.Image) -> np.ndarray:
    """按中性色印刷墨水（纯白/纯黑）+ 完整能量圆标检测固定印刷区，排除暖色/彩色背景高光与花纹。"""
    arr = np.array(card_rgba.convert("RGB"), dtype=np.float32) / 255.0
    h, w = arr.shape[:2]
    lum = 0.2126 * arr[:, :, 0] + 0.7152 * arr[:, :, 1] + 0.0722 * arr[:, :, 2]
    sat = np.max(arr, axis=2) - np.min(arr, axis=2)

    # 1. 严格以中性无色纯白/纯黑作为印刷墨水核心，彻底排除暖黄/粉红/淡绿背景高光
    white_core = (lum > 0.87) & (sat < 0.08)
    white_aa = (lum > 0.76) & (sat < 0.10)
    dark_core = (lum < 0.12) & (sat < 0.10)
    dark_aa = (lum < 0.18) & (sat < 0.12)

    if not HAS_CV2:
        band_mask = np.zeros((h, w), dtype=bool)
        band_mask[int(0.025 * h):int(0.18 * h), int(0.03 * w):int(0.96 * w)] = True
        band_mask[int(0.50 * h):int(0.96 * h), int(0.03 * w):int(0.97 * w)] = True
        return ((white_core | dark_core) & band_mask).astype(np.uint8) * 255

    # 只保留紧贴核心白字/黑字的抗锯齿边缘
    k_aa = cv2.getStructuringElement(cv2.MORPH_CROSS, (3, 3))
    white_ink = white_core | (white_aa & (cv2.dilate(white_core.astype(np.uint8), k_aa) > 0))
    dark_ink = dark_core | (dark_aa & (cv2.dilate(dark_core.astype(np.uint8), k_aa) > 0))

    k_near = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
    near_dark = cv2.dilate(dark_ink.astype(np.uint8), k_near) > 0
    near_white = cv2.dilate(white_ink.astype(np.uint8), k_near) > 0
    outlined_text = (white_ink & near_dark) | (dark_ink & near_white)

    band_mask = np.zeros((h, w), dtype=bool)
    band_mask[int(0.025 * h):int(0.18 * h), int(0.03 * w):int(0.96 * w)] = True
    band_mask[int(0.50 * h):int(0.96 * h), int(0.03 * w):int(0.97 * w)] = True

    raw_hits = (outlined_text & band_mask).astype(np.uint8) * 255

    # 2. 过滤孤立碎点与斜向细长背景线条
    num_labels, labels, stats, _ = cv2.connectedComponentsWithStats(raw_hits, connectivity=8)
    clean = np.zeros((h, w), dtype=np.uint8)
    max_text_h = int(0.085 * h)
    for idx in range(1, num_labels):
        area = int(stats[idx, cv2.CC_STAT_AREA])
        comp_w = int(stats[idx, cv2.CC_STAT_WIDTH])
        comp_h = int(stats[idx, cv2.CC_STAT_HEIGHT])
        x0 = int(stats[idx, cv2.CC_STAT_LEFT])
        y0 = int(stats[idx, cv2.CC_STAT_TOP])
        if area < 14:
            continue
        if comp_h > max_text_h and comp_w < int(0.35 * w):
            continue
        # 剔除周围无同行文字邻接的孤立背景碎点
        if area < 140:
            x_pad0, x_pad1 = max(0, x0 - 18), min(w, x0 + comp_w + 18)
            y_pad0, y_pad1 = max(0, y0 - 4), min(h, y0 + comp_h + 4)
            neighbor_area = int(np.sum(raw_hits[y_pad0:y_pad1, x_pad0:x_pad1] > 0)) - area
            if neighbor_area < 24:
                continue
        clean[labels == idx] = 255

    # 3. 精准补全技能/HP/弱点/撤退能量圆标（包含彩色能量圆盘与无色银白外环）
    # 3a. 无色/高对比圆标外轮廓（仅用中性色或高饱和能量色）
    orb_cand = (
        (outlined_text | ((sat > 0.48) & (lum > 0.18))) & band_mask
    ).astype(np.uint8) * 255
    orb_cand = cv2.morphologyEx(orb_cand, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)))
    contours, _ = cv2.findContours(orb_cand, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    min_orb, max_orb = max(12, int(0.020 * w)), max(42, int(0.062 * w))
    for cnt in contours:
        bx, by, bw, bh = cv2.boundingRect(cnt)
        if min_orb <= bw <= max_orb and min_orb <= bh <= max_orb:
            aspect = bw / float(max(1, bh))
            area = cv2.contourArea(cnt)
            fill_ratio = area / float(max(1, bw * bh))
            if 0.78 <= aspect <= 1.28 and fill_ratio >= 0.48:
                cx, cy = bx + bw // 2, by + bh // 2
                r = max(bw, bh) // 2 + 1
                cv2.circle(clean, (cx, cy), r, 255, thickness=-1)

    # 3b. 彩色属性圆标（如火/水/草/雷）：高饱和圆形底盘内包含暗色或高亮属性符号
    vivid_orbs = ((sat > 0.55) & (np.max(arr, axis=2) > 0.55) & band_mask).astype(np.uint8) * 255
    vivid_orbs = cv2.morphologyEx(
        vivid_orbs, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    )
    v_cnts, _ = cv2.findContours(vivid_orbs, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    for cnt in v_cnts:
        bx, by, bw, bh = cv2.boundingRect(cnt)
        if min_orb <= bw <= max_orb and min_orb <= bh <= max_orb:
            aspect = bw / float(max(1, bh))
            fill_ratio = cv2.contourArea(cnt) / float(max(1, bw * bh))
            if 0.75 <= aspect <= 1.32 and fill_ratio >= 0.42:
                inner_lum = lum[by : by + bh, bx : bx + bw]
                if np.sum(inner_lum < 0.14) >= 20 or np.sum((inner_lum > 0.85) & (sat[by : by + bh, bx : bx + bw] < 0.15)) >= 20:
                    cx, cy = bx + bw // 2, by + bh // 2
                    r = max(bw, bh) // 2 + 2
                    cv2.circle(clean, (cx, cy), r, 255, thickness=-1)

    # 仅填充极小的封闭文字/图标内部孔洞（如能量标、字母内部），不糊字间背景花纹
    inner_cnts, _ = cv2.findContours(clean, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_SIMPLE)
    for cnt in inner_cnts:
        if cv2.contourArea(cnt) < (w * h * 0.0015):
            cv2.drawContours(clean, [cnt], -1, 255, thickness=-1)

    k_tight = cv2.getStructuringElement(cv2.MORPH_CROSS, (3, 3))
    return cv2.dilate(clean, k_tight)


def defringe_straight_alpha(rgba: Image.Image, radius: int = 2) -> Image.Image:
    """清理直通 Alpha 边缘的背景混色，同时保护透明像素不被污染。"""
    arr = np.array(rgba.convert("RGBA"), dtype=np.uint8)
    alpha = arr[:, :, 3]
    # 对半透明边缘像素，用内部完全不透明像素的色彩向外扩张替换底色污染
    opaque = alpha >= 230
    if not np.any(opaque):
        return rgba

    rgb = arr[:, :, :3].copy()
    if HAS_CV2:
        # 使用最近邻内部色向外涂抹半透明边缘
        inv_opaque = (~opaque).astype(np.uint8) * 255
        _, labels = cv2.distanceTransformWithLabels(
            inv_opaque, cv2.DIST_L2, 3, labelType=cv2.DIST_LABEL_PIXEL
        )
        opaque_coords = np.argwhere(opaque)
        # 仅对 edge (0 < alpha < 230) 做平滑替换
        edge = (alpha > 0) & (alpha < 230)
        if np.any(edge) and len(opaque_coords) > 0:
            # 简单安全做法：用高斯/均值膨胀内部 RGB 覆盖 edge
            dilated_rgb = rgb.copy()
            kernel = np.ones((radius * 2 + 1, radius * 2 + 1), np.uint8)
            for c in range(3):
                # 仅以 opaque 像素作为有效值扩张
                valid = np.where(opaque, rgb[:, :, c], 0)
                cnt = cv2.dilate(opaque.astype(np.uint8), kernel)
                mx = cv2.dilate(valid, kernel)
                dilated_rgb[:, :, c] = np.where(cnt > 0, mx, rgb[:, :, c])
            rgb[edge] = dilated_rgb[edge]

    out = arr.copy()
    out[:, :, :3] = rgb
    # 彻底清空极低 alpha 噪点
    out[alpha < 4, 3] = 0
    return Image.fromarray(out, mode="RGBA")


def extract_subject(
    card_rgba: Image.Image,
    win_box: tuple[int, int, int, int],
    backend: str = "auto",
    gemini_model: str = "gemini-2.5-flash-image",
    api_key: str | None = None,
) -> Image.Image:
    """从整卡中提取主体层 (返回整卡尺寸的直通 RGBA 图像)。"""
    wx0, wy0, wx1, wy1 = win_box
    crop = card_rgba.crop((wx0, wy0, wx1, wy1)).convert("RGBA")

    chosen = backend
    if chosen == "auto":
        if HAS_REMBG:
            chosen = "rembg"
        elif HAS_CV2:
            chosen = "grabcut"
        elif HAS_GENAI and (api_key or os.environ.get("GEMINI_API_KEY")):
            chosen = "gemini"
        else:
            raise RuntimeError(
                "没有可用的抠图后端。请安装 rembg 或 opencv-python-headless，"
                "或提供 --subject / --layers-dir 使用外部拆好的图层。"
            )

    if chosen == "rembg":
        if not HAS_REMBG:
            raise RuntimeError("指定了 rembg 后端，但未安装 rembg。")
        subj_crop = rembg.remove(crop)
        if not isinstance(subj_crop, Image.Image):
            subj_crop = Image.open(io.BytesIO(subj_crop))
        subj_crop = subj_crop.convert("RGBA")
    elif chosen == "grabcut":
        if not HAS_CV2:
            raise RuntimeError("指定了 grabcut 后端，但未安装 opencv-python-headless。")
        subj_crop = _extract_subject_grabcut(crop)
    elif chosen == "gemini":
        subj_crop = _extract_subject_gemini(crop, model=gemini_model, api_key=api_key)
    else:
        raise ValueError(f"未知抠图后端: {chosen}")

    subj_crop = defringe_straight_alpha(subj_crop)
    full = Image.new("RGBA", card_rgba.size, (0, 0, 0, 0))
    full.paste(subj_crop, (wx0, wy0))
    return full


def _extract_subject_grabcut(crop_rgba: Image.Image) -> Image.Image:
    """使用 OpenCV GrabCut 作为离线兜底主体分割。"""
    rgb = np.array(crop_rgba.convert("RGB"), dtype=np.uint8)
    bgr = cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR)
    h, w = bgr.shape[:2]
    mask = np.zeros((h, w), np.uint8)
    # 中心 72% 区域作为可能前景矩形
    rect = (int(w * 0.14), int(h * 0.08), int(w * 0.72), int(h * 0.80))
    bgd_model = np.zeros((1, 65), np.float64)
    fgd_model = np.zeros((1, 65), np.float64)
    cv2.grabCut(bgr, mask, rect, bgd_model, fgd_model, 5, cv2.GC_INIT_WITH_RECT)
    fg_mask = np.where((mask == cv2.GC_FGD) | (mask == cv2.GC_PR_FGD), 255, 0).astype(np.uint8)
    # 轻微羽化边缘避免锯齿
    fg_mask = cv2.GaussianBlur(fg_mask, (3, 3), 0.7)
    out = np.dstack([rgb, fg_mask])
    return Image.fromarray(out, mode="RGBA")


def _extract_subject_gemini(
    crop_rgba: Image.Image, model: str, api_key: str | None = None
) -> Image.Image:
    """参考 langcore-live2d-studio 思路，调用 Gemini / Banana 图像编辑提取纯主体。"""
    if not HAS_GENAI:
        raise RuntimeError("未安装 google-genai，无法使用 gemini 后端。")
    resolved_key = (api_key or os.environ.get("GEMINI_API_KEY") or "").strip()
    if not resolved_key:
        raise RuntimeError("未设置 GEMINI_API_KEY，请在客户端输入或配置环境变量。")

    client = genai.Client(api_key=resolved_key)
    prompt = (
        "Extract ONLY the main foreground character/subject from this trading card illustration "
        "on a solid pure magenta (#FF00FF) flat background. Keep the character's exact pose, "
        "proportions, pixel position, colors, and outlines completely unchanged. Remove all "
        "background scenery, card frames, and text."
    )
    buf = io.BytesIO()
    crop_rgba.convert("RGB").save(buf, format="PNG")
    response = client.models.generate_content(
        model=model,
        contents=[
            genai_types.Part.from_bytes(data=buf.getvalue(), mime_type="image/png"),
            prompt,
        ],
    )
    for part in response.candidates[0].content.parts:
        if part.inline_data is not None:
            gen_img = Image.open(io.BytesIO(part.inline_data.data)).convert("RGBA")
            if gen_img.size != crop_rgba.size:
                gen_img = gen_img.resize(crop_rgba.size, Image.Resampling.LANCZOS)
            # 简单色键抠除 #FF00FF，再与原图像素对齐混合，保留原图 100% 画质
            arr = np.array(gen_img, dtype=np.float32)
            dist = np.sqrt(
                (arr[:, :, 0] - 255.0) ** 2 + arr[:, :, 1] ** 2 + (arr[:, :, 2] - 255.0) ** 2
            )
            alpha = np.clip((dist - 40.0) / 80.0, 0.0, 1.0)
            orig = np.array(crop_rgba, dtype=np.uint8)
            orig[:, :, 3] = np.round(alpha * 255.0).astype(np.uint8)
            return Image.fromarray(orig, mode="RGBA")
    raise RuntimeError("Gemini 未返回图像结果。")


def _reconstruct_background_gemini(
    padded_card_rgba: Image.Image,
    erase_mask: np.ndarray,
    model: str,
    api_key: str | None = None,
) -> Image.Image:
    """使用 Gemini / Banana 图像编辑擦除主体与印刷文字并补绘连续背景。"""
    if not HAS_GENAI:
        raise RuntimeError("未安装 google-genai，无法使用 gemini 背景补绘。")
    resolved_key = (api_key or os.environ.get("GEMINI_API_KEY") or "").strip()
    if not resolved_key:
        raise RuntimeError("未设置 GEMINI_API_KEY，请在客户端输入或配置环境变量。")

    # 将擦除区域标成高饱和洋红遮罩引导模型精准补绘
    arr = np.array(padded_card_rgba.convert("RGB"), dtype=np.uint8)
    masked = arr.copy()
    hole = erase_mask > 127
    masked[hole] = np.array([255, 0, 255], dtype=np.uint8)
    guide_img = Image.fromarray(masked, mode="RGB")

    buf = io.BytesIO()
    guide_img.save(buf, format="PNG")
    prompt = (
        "Inpaint and seamlessly reconstruct the background scene in this trading card image. "
        "Completely remove all solid magenta (#FF00FF) masked areas, any foreground characters, "
        "card frames, and overlaid text/numbers. Fill the masked regions naturally matching the "
        "surrounding art style, perspective, lighting, and textures so it looks like a continuous, "
        "clean background illustration. Keep all unmasked background areas aligned."
    )
    client = genai.Client(api_key=resolved_key)
    response = client.models.generate_content(
        model=model,
        contents=[
            genai_types.Part.from_bytes(data=buf.getvalue(), mime_type="image/png"),
            prompt,
        ],
    )
    for part in response.candidates[0].content.parts:
        if part.inline_data is not None:
            gen_img = Image.open(io.BytesIO(part.inline_data.data)).convert("RGBA")
            if gen_img.size != padded_card_rgba.size:
                gen_img = gen_img.resize(padded_card_rgba.size, Image.Resampling.LANCZOS)
            # 仅替换擦除区域（羽化融合），未擦除区严格保留原图像素确保 0° 零偏移
            gen_arr = np.array(gen_img, dtype=np.float32)[:, :, :3]
            orig_arr = arr.astype(np.float32)
            blend = (erase_mask > 127).astype(np.float32)
            if HAS_CV2:
                blend = cv2.GaussianBlur(blend, (9, 9), 2.5)
            blend_3 = blend[:, :, None]
            merged = np.clip(orig_arr * (1.0 - blend_3) + gen_arr * blend_3, 0, 255).astype(np.uint8)
            out = np.dstack([merged, np.full(merged.shape[:2], 255, dtype=np.uint8)])
            return Image.fromarray(out, mode="RGBA")
    raise RuntimeError("Gemini 背景补绘未返回图像结果。")


def build_erase_mask(
    padded_size: tuple[int, int],
    card_size: tuple[int, int],
    pad_box: tuple[int, int, int, int],
    padded_erase_mask: np.ndarray,
    erase_dilate_px: int = 8,
    print_mask_padded: np.ndarray | None = None,
) -> np.ndarray:
    """构建 125% 画幅上的完整擦除蒙版（主体/前景 + 扩张 + 印刷文字 + 卡外扩展区）。"""
    mask = (padded_erase_mask > 20).astype(np.uint8) * 255
    if print_mask_padded is not None:
        mask = np.maximum(mask, (print_mask_padded > 127).astype(np.uint8) * 255)

    if erase_dilate_px > 0:
        if HAS_CV2:
            k = cv2.getStructuringElement(
                cv2.MORPH_ELLIPSE, (erase_dilate_px * 2 + 1, erase_dilate_px * 2 + 1)
            )
            mask = cv2.dilate(mask, k)
        else:
            pil_m = Image.fromarray(mask, mode="L").filter(
                ImageFilter.MaxFilter(erase_dilate_px * 2 + 1)
            )
            mask = np.array(pil_m, dtype=np.uint8)

    # 标记整卡边界之外的 12.5% 扩展区域，确保一起参与纹理补绘而非边缘拉伸
    px0, py0, px1, py1 = pad_box
    cw, ch = card_size
    out_w, out_h = padded_size
    in_x0 = max(0, -px0)
    in_y0 = max(0, -py0)
    in_x1 = min(out_w, cw - px0)
    in_y1 = min(out_h, ch - py0)
    border_mask = np.full((out_h, out_w), 255, dtype=np.uint8)
    if in_x1 > in_x0 and in_y1 > in_y0:
        border_mask[in_y0:in_y1, in_x0:in_x1] = 0
    return np.maximum(mask, border_mask)


def reconstruct_background(
    padded_card_rgba: Image.Image,
    erase_mask: np.ndarray,
    use_gemini: bool = True,
    gemini_model: str = "gemini-2.5-flash-image",
    api_key: str | None = None,
) -> Image.Image:
    """在 125% 扩展画布上使用生成式纹理补绘重建背景（禁止模糊/涂抹伪补绘）。"""
    if not use_gemini:
        raise RuntimeError(
            "按《卡牌分层视差制作规范》禁止使用模糊/涂抹伪补绘生成 background.png。\n"
            "请启用 Banana 3 / Gemini 补绘（配置 GEMINI_API_KEY），或传入外部精修后的 --background。"
        )
    return _reconstruct_background_gemini(
        padded_card_rgba, erase_mask, model=gemini_model, api_key=api_key
    )


def verify_alignment(
    card_rgba: Image.Image,
    win_box: tuple[int, int, int, int],
    pad_box: tuple[int, int, int, int],
    bg_padded: Image.Image,
    subj_padded: Image.Image,
    fg_padded: Image.Image | None,
    print_mask: Image.Image | None,
) -> tuple[dict[str, float], Image.Image]:
    """校验 0° 正视叠图是否与原卡对齐，返回误差指标与叠图预览。"""
    wx0, wy0, wx1, wy1 = win_box
    px0, py0, _, _ = pad_box
    rel_box = (wx0 - px0, wy0 - py0, wx1 - px0, wy1 - py0)

    comp = bg_padded.crop(rel_box).convert("RGBA")
    comp = Image.alpha_composite(comp, subj_padded.crop(rel_box).convert("RGBA"))
    if fg_padded is not None:
        comp = Image.alpha_composite(comp, fg_padded.crop(rel_box).convert("RGBA"))

    orig_crop = card_rgba.crop(win_box).convert("RGBA")
    c_arr = np.array(comp, dtype=np.float32)[:, :, :3]
    o_arr = np.array(orig_crop, dtype=np.float32)[:, :, :3]

    if print_mask is not None:
        pm = np.array(print_mask.crop(win_box), dtype=np.uint8)[:, :, 0]
        valid = pm < 128
    else:
        valid = np.ones(o_arr.shape[:2], dtype=bool)

    if np.any(valid):
        diff = np.abs(c_arr[valid] - o_arr[valid])
        rmse = float(np.sqrt(np.mean(diff ** 2)))
        max_diff = float(np.max(diff))
    else:
        rmse, max_diff = 0.0, 0.0

    return {"rmse_rgb_0_255": round(rmse, 3), "max_diff_0_255": round(max_diff, 2)}, comp


def update_samples_json(
    samples_path: Path,
    card_key: str,
    window_norm: Sequence[float],
    has_foreground: bool,
    has_print_mask: bool,
) -> None:
    """将样卡元数据写入 m0_poke_holo_parallax/samples.json。"""
    data: dict[str, Any] = {}
    if samples_path.is_file():
        data = json.loads(samples_path.read_text(encoding="utf-8"))
    entry = data.get(card_key, {})
    entry["foreground"] = bool(has_foreground)
    entry["window"] = [round(float(x), 4) for x in window_norm]
    entry["print_mask"] = bool(has_print_mask)
    data[card_key] = entry
    samples_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def run_pipeline(
    input_path: Path,
    out_dir: Path | None = None,
    mode: str = "full_art",
    window: Sequence[float] | None = None,
    backend: str = "auto",
    gemini_model: str = "gemini-2.5-flash-image",
    gemini_inpaint: bool = False,
    bg_mode: str = "auto",
    api_key: str | None = None,
    background_path: Path | None = None,
    subject_path: Path | None = None,
    foreground_path: Path | None = None,
    print_mask_path: Path | None = None,
    print_regions: Sequence[Sequence[float]] | None = None,
    auto_print_mask: bool = False,
    erase_dilate: int = 8,
    feather: int = 8,
    update_samples: str | None = None,
    debug: bool = False,
) -> dict[str, Any]:
    """执行完整拆图与规范打包流水线，返回元数据及产物路径字典。"""
    if not input_path.is_file():
        raise FileNotFoundError(f"找不到输入图片: {input_path}")

    root = find_workspace_root()
    scratch = Path(os.environ.get("CCG_TMP_TASK") or root / "tmp" / "experiments" / "parallax_split")
    resolved_out = out_dir or (scratch / input_path.stem)
    resolved_out.mkdir(parents=True, exist_ok=True)

    window_norm = tuple(window) if window else (FULL_ART_WINDOW if mode == "full_art" else CLASSIC_WINDOW)
    card_rgba = Image.open(input_path).convert("RGBA")
    win_box, pad_box = compute_padded_crop_box(card_rgba.size, window_norm, PAD_RATIO)

    print_mask_img = build_print_mask(
        card_rgba,
        regions_norm=print_regions,
        custom_mask_path=print_mask_path,
        auto_text=auto_print_mask,
        feather_px=feather,
    )

    padded_size = (pad_box[2] - pad_box[0], pad_box[3] - pad_box[1])

    if subject_path is not None:
        subj_src = Image.open(subject_path).convert("RGBA")
        if subj_src.size == padded_size:
            subj_padded = defringe_straight_alpha(subj_src)
        else:
            if subj_src.size != card_rgba.size:
                subj_src = subj_src.resize(card_rgba.size, Image.Resampling.LANCZOS)
            subj_full = defringe_straight_alpha(subj_src)
            subj_padded = crop_with_padding(subj_full, pad_box, (0, 0, 0, 0), edge_extend=False)
    else:
        subj_full = extract_subject(
            card_rgba,
            win_box,
            backend=backend,
            gemini_model=gemini_model,
            api_key=api_key,
        )
        subj_padded = crop_with_padding(subj_full, pad_box, (0, 0, 0, 0), edge_extend=False)

    fg_padded: Image.Image | None = None
    if foreground_path is not None:
        fg_src = Image.open(foreground_path).convert("RGBA")
        if fg_src.size == padded_size:
            fg_padded = defringe_straight_alpha(fg_src)
        else:
            if fg_src.size != card_rgba.size:
                fg_src = fg_src.resize(card_rgba.size, Image.Resampling.LANCZOS)
            fg_full = defringe_straight_alpha(fg_src)
            fg_padded = crop_with_padding(fg_full, pad_box, (0, 0, 0, 0), edge_extend=False)

    bg_padded: Image.Image | None = None
    hole_mask_path = resolved_out / "background_hole_mask.png"
    masked_bg_path = resolved_out / "background_masked.png"

    if background_path is not None:
        bg_src = Image.open(background_path).convert("RGBA")
        if bg_src.size == subj_padded.size:
            bg_padded = bg_src
        else:
            if bg_src.size != card_rgba.size:
                bg_src = bg_src.resize(card_rgba.size, Image.Resampling.LANCZOS)
            bg_padded = crop_with_padding(bg_src, pad_box, edge_extend=True)
        bg_arr = np.array(bg_padded, dtype=np.uint8)
        bg_arr[:, :, 3] = 255
        bg_padded = Image.fromarray(bg_arr, mode="RGBA")
    else:
        card_padded = crop_with_padding(card_rgba, pad_box, (0, 0, 0, 0), edge_extend=False)
        erase_alpha = np.array(subj_padded, dtype=np.uint8)[:, :, 3]
        if fg_padded is not None:
            erase_alpha = np.maximum(erase_alpha, np.array(fg_padded, dtype=np.uint8)[:, :, 3])
        pm_padded_arr = None
        if print_mask_img is not None:
            pm_padded = crop_with_padding(print_mask_img, pad_box, (0, 0, 0, 0), edge_extend=False)
            pm_padded_arr = np.array(pm_padded, dtype=np.uint8)[:, :, 0]

        full_erase_mask = build_erase_mask(
            subj_padded.size,
            card_rgba.size,
            pad_box,
            erase_alpha,
            erase_dilate_px=erase_dilate,
            print_mask_padded=pm_padded_arr,
        )
        # 始终导出待补绘擦除蒙版与挖空底图，方便美术或外部工具精修
        Image.fromarray(full_erase_mask, mode="L").save(hole_mask_path, format="PNG")
        masked_arr = np.array(card_padded, dtype=np.uint8)
        masked_arr[full_erase_mask > 127, 3] = 0
        Image.fromarray(masked_arr, mode="RGBA").save(masked_bg_path, format="PNG")

        should_use_gemini = bg_mode == "gemini" or (
            bg_mode == "auto" and (gemini_inpaint or backend == "gemini")
        )
        if bg_mode == "mask_only":
            bg_padded = None
        elif should_use_gemini:
            bg_padded = reconstruct_background(
                card_padded,
                full_erase_mask,
                use_gemini=True,
                gemini_model=gemini_model,
                api_key=api_key,
            )
        else:
            raise RuntimeError(
                "按《卡牌分层视差制作规范》已禁用模糊伪补绘。\n"
                f"已导出主体层与待补绘蒙版至 {resolved_out}。\n"
                "请开启 Banana 3 / Gemini 补绘（提供 GEMINI_API_KEY），或传入精修后的 --background。"
            )

    bg_path = resolved_out / "background.png"
    subj_path = resolved_out / "subject.png"
    subj_padded.save(subj_path, format="PNG")
    if bg_padded is not None:
        bg_padded.save(bg_path, format="PNG")

    fg_out_path = resolved_out / "foreground.png"
    if fg_padded is not None:
        fg_padded.save(fg_out_path, format="PNG")

    pm_out_path = resolved_out / "print_mask.png"
    if print_mask_img is not None:
        print_mask_img.save(pm_out_path, format="PNG")

    metrics: dict[str, float] = {"rmse_rgb_0_255": 0.0, "max_diff_0_255": 0.0}
    comp_out_path = resolved_out / "preview_composite.png"
    if bg_padded is not None:
        metrics, comp_preview = verify_alignment(
            card_rgba, win_box, pad_box, bg_padded, subj_padded, fg_padded, print_mask_img
        )
        if debug:
            comp_preview.save(comp_out_path, format="PNG")

    meta = {
        "source": str(input_path),
        "card_size": list(card_rgba.size),
        "window": [round(x, 6) for x in window_norm],
        "window_px": list(win_box),
        "padded_px": list(pad_box),
        "padded_size": list(subj_padded.size),
        "foreground": fg_padded is not None,
        "print_mask": print_mask_img is not None,
        "background_reconstructed": bg_padded is not None,
        "alignment": metrics,
    }
    (resolved_out / "parallax_meta.json").write_text(
        json.dumps(meta, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )

    if update_samples and bg_padded is not None:
        samples_path = (
            root / "godot" / "assets" / "cards" / "illustrations" / "m0_poke_holo_parallax" / "samples.json"
        )
        update_samples_json(
            samples_path,
            update_samples,
            window_norm,
            fg_padded is not None,
            print_mask_img is not None,
        )

    return {
        "out_dir": str(resolved_out),
        "meta": meta,
        "files": {
            "background": str(bg_path) if bg_padded is not None else None,
            "background_hole_mask": str(hole_mask_path) if hole_mask_path.is_file() else None,
            "background_masked": str(masked_bg_path) if masked_bg_path.is_file() else None,
            "subject": str(subj_path),
            "foreground": str(fg_out_path) if fg_padded is not None else None,
            "print_mask": str(pm_out_path) if print_mask_img is not None else None,
            "preview_composite": str(comp_out_path) if (debug and bg_padded is not None) else None,
        },
    }


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="CCG 卡牌分层视差拆图与规范打包工具 (对齐《卡牌分层视差制作规范.md》)"
    )
    parser.add_argument("input", type=Path, help="原始整卡 PNG 路径")
    parser.add_argument(
        "--mode",
        choices=("full_art", "window"),
        default="full_art",
        help="版式预设: full_art (全画幅, 默认) 或 window (传统插画窗)",
    )
    parser.add_argument(
        "--window",
        type=parse_rect4,
        default=None,
        help="自定义归一化视差画幅 left,top,right,bottom (覆盖 --mode 默认值)",
    )
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=None,
        help="输出目录；未指定时默认输出到 ./tmp/experiments/parallax_split/<输入文件名>/",
    )
    parser.add_argument(
        "--backend",
        choices=("auto", "rembg", "grabcut", "gemini"),
        default="auto",
        help="自动拆图的主体提取后端 (默认 auto)",
    )
    parser.add_argument(
        "--gemini-model",
        default="gemini-2.5-flash-image",
        help="使用 gemini 后端时的模型名称",
    )
    parser.add_argument(
        "--gemini-inpaint",
        action="store_true",
        help="使用 Gemini / Banana 3 补绘背景（需设置 GEMINI_API_KEY）",
    )
    parser.add_argument(
        "--bg-mode",
        choices=("auto", "gemini", "mask_only"),
        default="auto",
        help="背景处理模式: auto (默认, 使用外部 --background 或 Gemini 补绘), gemini, mask_only (仅导出挖空底图与擦除蒙版)",
    )
    parser.add_argument("--background", type=Path, default=None, help="已有整卡尺寸背景图路径 (跳过自动补绘)")
    parser.add_argument("--subject", type=Path, default=None, help="已有整卡尺寸主体透明图路径 (跳过自动抠图)")
    parser.add_argument("--foreground", type=Path, default=None, help="已有整卡尺寸前景透明图路径 (可选)")
    parser.add_argument("--print-mask", type=Path, default=None, help="已有印刷保护遮罩路径")
    parser.add_argument(
        "--print-regions",
        type=Path,
        default=None,
        help="印刷保护矩形列表 JSON 文件 (元素为 [left,top,right,bottom] 归一化坐标)",
    )
    parser.add_argument(
        "--auto-print-mask",
        action="store_true",
        help="自动检测全画幅印刷文字区并生成 print_mask.png",
    )
    parser.add_argument(
        "--erase-dilate",
        type=int,
        default=8,
        help="背景擦除蒙版向外的像素扩张半径，用于清除描边/投影/混色 (默认 8)",
    )
    parser.add_argument(
        "--feather",
        type=int,
        default=8,
        help="print_mask.png G 通道边缘平滑衰减像素宽度 (默认 8)",
    )
    parser.add_argument(
        "--update-samples",
        type=str,
        default=None,
        help="若指定卡号 key (如 swsh8_250)，同步更新 m0_poke_holo_parallax/samples.json",
    )
    parser.add_argument("--debug", action="store_true", help="额外输出 0° 叠图检查图 preview_composite.png")

    args = parser.parse_args(argv)
    if not args.input.is_file():
        print(f"[ERROR] 找不到输入图片: {args.input}", file=sys.stderr)
        return 1

    regions_data = None
    if args.print_regions is not None:
        regions_data = json.loads(args.print_regions.read_text(encoding="utf-8"))

    result = run_pipeline(
        input_path=args.input,
        out_dir=args.out_dir,
        mode=args.mode,
        window=args.window,
        backend=args.backend,
        gemini_model=args.gemini_model,
        gemini_inpaint=args.gemini_inpaint,
        bg_mode=args.bg_mode,
        background_path=args.background,
        subject_path=args.subject,
        foreground_path=args.foreground,
        print_mask_path=args.print_mask,
        print_regions=regions_data,
        auto_print_mask=args.auto_print_mask,
        erase_dilate=args.erase_dilate,
        feather=args.feather,
        update_samples=args.update_samples,
        debug=args.debug,
    )
    meta = result["meta"]
    print(f"[OK] 拆图完成: {result['out_dir']}")
    print(
        f"     整卡尺寸: {meta['card_size'][0]}x{meta['card_size'][1]} -> "
        f"125%画层尺寸: {meta['padded_size'][0]}x{meta['padded_size'][1]}"
    )
    print(
        f"     0°叠图误差: RMSE={meta['alignment']['rmse_rgb_0_255']}, "
        f"MaxDiff={meta['alignment']['max_diff_0_255']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
