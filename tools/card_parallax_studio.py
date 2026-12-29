#!/usr/bin/env python3
"""CCG 卡牌分层视差拆图客户端 (支持 Banana 3 / Gemini 与本地离线拆层)。"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import threading
import tkinter as tk
from pathlib import Path
from tkinter import filedialog, messagebox, ttk
from typing import Any

from PIL import Image, ImageDraw, ImageTk

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import card_parallax_splitter as splitter  # noqa: E402


BG_DARK = "#161920"
BG_PANEL = "#20242d"
BG_CARD = "#292e3a"
FG_TEXT = "#eef1f6"
FG_MUTED = "#9aa4b5"
ACCENT = "#4f8cff"

DEFAULT_MODELS = [
    "gemini-2.5-flash-image",
    "gemini-3-pro-image-preview",
    "gemini-2.0-flash-exp-image-generation",
]


class ParallaxStudioApp(tk.Tk):
    """卡牌分层视差可视化拆图桌面客户端。"""

    def __init__(self) -> None:
        super().__init__()
        self.root_dir = splitter.find_workspace_root()
        self.default_cards_dir = (
            self.root_dir / "godot" / "assets" / "cards" / "illustrations" / "m0_poke_holo"
        )
        local_data = Path(os.environ.get("LOCALAPPDATA") or Path.home() / ".local" / "share")
        self.config_path = local_data / "CCG" / "parallax_studio_config.json"
        previous = self.root_dir / "tmp" / "parallax_studio_config.json"
        if previous.is_file() and not self.config_path.exists():
            self.config_path.parent.mkdir(parents=True, exist_ok=True)
            self.config_path.write_bytes(previous.read_bytes())

        self.title("CCG 卡牌分层视差拆图客户端 (Banana 3 / 本地)")
        self.geometry("1220x820")
        self.minsize(980, 680)
        self.configure(bg=BG_DARK)

        self._config_data = self._load_config()
        default_input = self._config_data.get("last_input", "")
        if not default_input and self.default_cards_dir.is_dir():
            first_png = next(sorted(self.default_cards_dir.glob("*.png")), None)
            if first_png is not None:
                default_input = str(first_png)
        self._input_path = tk.StringVar(value=default_input)
        self._out_dir = tk.StringVar(value=self._config_data.get("last_out_dir", ""))
        self._backend = tk.StringVar(value=self._config_data.get("backend", "gemini"))
        self._api_key = tk.StringVar(
            value=self._config_data.get("api_key", os.environ.get("GEMINI_API_KEY", ""))
        )
        self._model = tk.StringVar(value=self._config_data.get("model", DEFAULT_MODELS[0]))
        self._gemini_inpaint = tk.BooleanVar(value=self._config_data.get("gemini_inpaint", True))
        self._mode = tk.StringVar(value=self._config_data.get("mode", "full_art"))
        self._auto_print = tk.BooleanVar(value=self._config_data.get("auto_print", True))
        self._erase_dilate = tk.IntVar(value=int(self._config_data.get("erase_dilate", 8)))
        self._feather = tk.IntVar(value=int(self._config_data.get("feather", 8)))
        self._show_key = tk.BooleanVar(value=False)

        self._manual_regions: list[tuple[float, float, float, float]] = []
        self._drag_start: tuple[int, int] | None = None
        self._drag_rect_id: int | None = None
        self._canvas_scale = 1.0
        self._canvas_offset = (0, 0)
        self._orig_image: Image.Image | None = None
        self._preview_photos: dict[str, ImageTk.PhotoImage] = {}
        self._last_result: dict[str, Any] | None = None
        self._is_running = False

        self._setup_styles()
        self._build_ui()
        if self._input_path.get() and Path(self._input_path.get()).is_file():
            self._load_input_preview(Path(self._input_path.get()))

    def _setup_styles(self) -> None:
        style = ttk.Style(self)
        style.theme_use("clam")
        style.configure("TFrame", background=BG_DARK)
        style.configure("Panel.TFrame", background=BG_PANEL)
        style.configure("TLabel", background=BG_PANEL, foreground=FG_TEXT, font=("Microsoft YaHei UI", 9))
        style.configure("Title.TLabel", background=BG_PANEL, foreground=FG_TEXT, font=("Microsoft YaHei UI", 10, "bold"))
        style.configure("Muted.TLabel", background=BG_PANEL, foreground=FG_MUTED, font=("Microsoft YaHei UI", 8))
        style.configure("TCheckbutton", background=BG_PANEL, foreground=FG_TEXT, font=("Microsoft YaHei UI", 9))
        style.configure("TRadiobutton", background=BG_PANEL, foreground=FG_TEXT, font=("Microsoft YaHei UI", 9))
        style.configure("TButton", font=("Microsoft YaHei UI", 9), padding=6)
        style.configure("Accent.TButton", font=("Microsoft YaHei UI", 10, "bold"), padding=8)
        style.configure("TNotebook", background=BG_DARK, borderwidth=0)
        style.configure("TNotebook.Tab", padding=(12, 6), font=("Microsoft YaHei UI", 9))

    def _build_ui(self) -> None:
        main = ttk.Frame(self)
        main.pack(fill=tk.BOTH, expand=True, padx=10, pady=10)

        # 左侧参数与操作面板
        left = ttk.Frame(main, style="Panel.TFrame", width=380)
        left.pack(side=tk.LEFT, fill=tk.Y, padx=(0, 10))
        left.pack_propagate(False)

        pad_x = 12
        # 1. 输入卡图
        ttk.Label(left, text="1. 原始整卡 PNG", style="Title.TLabel").pack(anchor="w", padx=pad_x, pady=(12, 4))
        row_in = ttk.Frame(left, style="Panel.TFrame")
        row_in.pack(fill=tk.X, padx=pad_x)
        ttk.Entry(row_in, textvariable=self._input_path).pack(side=tk.LEFT, fill=tk.X, expand=True, padx=(0, 6))
        ttk.Button(row_in, text="选择...", command=self._pick_input).pack(side=tk.RIGHT)

        # 2. Banana 3 / 拆层引擎
        ttk.Label(left, text="2. 拆层引擎 (Banana 3 / 本地)", style="Title.TLabel").pack(
            anchor="w", padx=pad_x, pady=(14, 4)
        )
        row_eng = ttk.Frame(left, style="Panel.TFrame")
        row_eng.pack(fill=tk.X, padx=pad_x)
        ttk.Label(row_eng, text="主体提取:").pack(side=tk.LEFT)
        eng_combo = ttk.Combobox(
            row_eng,
            textvariable=self._backend,
            values=("gemini", "auto", "rembg", "grabcut"),
            state="readonly",
            width=14,
        )
        eng_combo.pack(side=tk.LEFT, padx=(8, 0))

        ttk.Label(left, text="Gemini / Banana API Key:", style="Muted.TLabel").pack(
            anchor="w", padx=pad_x, pady=(8, 2)
        )
        row_key = ttk.Frame(left, style="Panel.TFrame")
        row_key.pack(fill=tk.X, padx=pad_x)
        self._key_entry = ttk.Entry(row_key, textvariable=self._api_key, show="*")
        self._key_entry.pack(side=tk.LEFT, fill=tk.X, expand=True, padx=(0, 6))
        ttk.Checkbutton(
            row_key, text="显示", variable=self._show_key, command=self._toggle_key_visibility
        ).pack(side=tk.RIGHT)

        row_model = ttk.Frame(left, style="Panel.TFrame")
        row_model.pack(fill=tk.X, padx=pad_x, pady=(6, 0))
        ttk.Label(row_model, text="模型名:").pack(side=tk.LEFT)
        ttk.Combobox(row_model, textvariable=self._model, values=DEFAULT_MODELS).pack(
            side=tk.LEFT, fill=tk.X, expand=True, padx=(8, 0)
        )

        ttk.Checkbutton(
            left,
            text="同时使用 Banana 3 / Gemini 补绘背景 (推荐)",
            variable=self._gemini_inpaint,
        ).pack(anchor="w", padx=pad_x, pady=(6, 0))

        # 3. 画幅与印刷保护
        ttk.Label(left, text="3. 版式与印刷保护 (print_mask)", style="Title.TLabel").pack(
            anchor="w", padx=pad_x, pady=(14, 4)
        )
        row_mode = ttk.Frame(left, style="Panel.TFrame")
        row_mode.pack(fill=tk.X, padx=pad_x)
        ttk.Radiobutton(row_mode, text="全画幅 (full_art)", variable=self._mode, value="full_art").pack(
            side=tk.LEFT, padx=(0, 12)
        )
        ttk.Radiobutton(row_mode, text="传统插画窗 (window)", variable=self._mode, value="window").pack(
            side=tk.LEFT
        )

        ttk.Checkbutton(
            left, text="自动检测文字/边框生成 print_mask", variable=self._auto_print
        ).pack(anchor="w", padx=pad_x, pady=(6, 2))

        row_mask_btn = ttk.Frame(left, style="Panel.TFrame")
        row_mask_btn.pack(fill=tk.X, padx=pad_x, pady=(2, 4))
        self._region_label = ttk.Label(row_mask_btn, text="手动框选区: 0 个 (可在右图拖拽)", style="Muted.TLabel")
        self._region_label.pack(side=tk.LEFT)
        ttk.Button(row_mask_btn, text="清空框选", command=self._clear_regions).pack(side=tk.RIGHT)

        row_sl = ttk.Frame(left, style="Panel.TFrame")
        row_sl.pack(fill=tk.X, padx=pad_x, pady=(4, 0))
        ttk.Label(row_sl, text="擦除扩张(px):").pack(side=tk.LEFT)
        ttk.Spinbox(row_sl, from_=0, to=30, textvariable=self._erase_dilate, width=5).pack(
            side=tk.LEFT, padx=(4, 12)
        )
        ttk.Label(row_sl, text="边缘衰减(px):").pack(side=tk.LEFT)
        ttk.Spinbox(row_sl, from_=0, to=30, textvariable=self._feather, width=5).pack(side=tk.LEFT, padx=(4, 0))

        # 4. 输出目录
        ttk.Label(left, text="4. 输出目录 (125% 规范资产)", style="Title.TLabel").pack(
            anchor="w", padx=pad_x, pady=(14, 4)
        )
        row_out = ttk.Frame(left, style="Panel.TFrame")
        row_out.pack(fill=tk.X, padx=pad_x)
        ttk.Entry(row_out, textvariable=self._out_dir).pack(side=tk.LEFT, fill=tk.X, expand=True, padx=(0, 6))
        ttk.Button(row_out, text="浏览...", command=self._pick_out_dir).pack(side=tk.RIGHT)

        row_quick = ttk.Frame(left, style="Panel.TFrame")
        row_quick.pack(fill=tk.X, padx=pad_x, pady=(4, 0))
        ttk.Button(row_quick, text="输出到 full_art_parallax_v2", command=self._set_godot_out).pack(
            side=tk.LEFT, fill=tk.X, expand=True, padx=(0, 4)
        )
        ttk.Button(row_quick, text="输出到 tmp 试验", command=self._set_tmp_out).pack(
            side=tk.LEFT, fill=tk.X, expand=True
        )

        # 5. 执行按钮区
        self._run_btn = ttk.Button(
            left, text="▶ 一键拆层生成", style="Accent.TButton", command=self._start_split
        )
        self._run_btn.pack(fill=tk.X, padx=pad_x, pady=(18, 6))

        row_act = ttk.Frame(left, style="Panel.TFrame")
        row_act.pack(fill=tk.X, padx=pad_x)
        ttk.Button(row_act, text="打开输出目录", command=self._open_out_dir).pack(
            side=tk.LEFT, fill=tk.X, expand=True, padx=(0, 4)
        )
        ttk.Button(row_act, text="Godot 冒烟校验", command=self._run_godot_smoke).pack(
            side=tk.LEFT, fill=tk.X, expand=True
        )

        # 日志区
        ttk.Label(left, text="运行日志", style="Title.TLabel").pack(anchor="w", padx=pad_x, pady=(12, 4))
        self._log_box = tk.Text(
            left,
            height=9,
            bg="#14171d",
            fg="#cfd6e3",
            relief=tk.FLAT,
            font=("Consolas", 8),
            wrap=tk.WORD,
        )
        self._log_box.pack(fill=tk.BOTH, expand=True, padx=pad_x, pady=(0, 12))

        # 右侧预览区
        right = ttk.Frame(main)
        right.pack(side=tk.RIGHT, fill=tk.BOTH, expand=True)

        self._tabs = ttk.Notebook(right)
        self._tabs.pack(fill=tk.BOTH, expand=True)

        self._canvases: dict[str, tk.Canvas] = {}
        tab_defs = [
            ("orig", "原卡 & 手动框选保护区"),
            ("subject", "主体层 (subject.png)"),
            ("background", "补绘背景 (background.png)"),
            ("print_mask", "印刷遮罩 (print_mask.png)"),
            ("composite", "0° 叠图对齐对比"),
        ]
        for key, title in tab_defs:
            frame = ttk.Frame(self._tabs)
            self._tabs.add(frame, text=title)
            canvas = tk.Canvas(frame, bg="#12141a", highlightthickness=0)
            canvas.pack(fill=tk.BOTH, expand=True)
            self._canvases[key] = canvas

        orig_canvas = self._canvases["orig"]
        orig_canvas.bind("<ButtonPress-1>", self._on_canvas_down)
        orig_canvas.bind("<B1-Motion>", self._on_canvas_drag)
        orig_canvas.bind("<ButtonRelease-1>", self._on_canvas_up)
        orig_canvas.bind("<Configure>", lambda _e: self._redraw_orig_canvas())

        self._status_bar = ttk.Label(
            right,
            text="就绪。选择一张卡牌 PNG，可在「原卡」视图左键拖拽框选额外印刷保护区。",
            background=BG_DARK,
            foreground=FG_MUTED,
        )
        self._status_bar.pack(fill=tk.X, pady=(6, 0))

    def _toggle_key_visibility(self) -> None:
        self._key_entry.configure(show="" if self._show_key.get() else "*")

    def _pick_input(self) -> None:
        initial_dir = (
            self.default_cards_dir
            if self.default_cards_dir.is_dir()
            else (self.root_dir / "godot" / "assets" / "cards" / "illustrations")
        )
        path = filedialog.askopenfilename(
            title="选择原始整卡 PNG",
            initialdir=str(initial_dir),
            filetypes=[("Image files", "*.png *.jpg *.jpeg *.webp"), ("All files", "*.*")],
        )
        if path:
            self._input_path.set(path)
            if not self._out_dir.get():
                self._set_tmp_out()
            self._load_input_preview(Path(path))

    def _pick_out_dir(self) -> None:
        path = filedialog.askdirectory(title="选择输出目录", initialdir=str(self.root_dir))
        if path:
            self._out_dir.set(path)

    def _set_godot_out(self) -> None:
        stem = Path(self._input_path.get()).stem if self._input_path.get() else "new_card"
        target = self.root_dir / "godot" / "assets" / "cards" / "illustrations" / "full_art_parallax_v2" / stem
        self._out_dir.set(str(target))

    def _set_tmp_out(self) -> None:
        stem = Path(self._input_path.get()).stem if self._input_path.get() else "new_card"
        scratch = Path(os.environ.get("CCG_TMP_TASK") or self.root_dir / "tmp" / "experiments" / "parallax_split")
        target = scratch / stem
        self._out_dir.set(str(target))

    def _clear_regions(self) -> None:
        self._manual_regions.clear()
        self._region_label.configure(text="手动框选区: 0 个 (可在右图拖拽)")
        self._redraw_orig_canvas()

    def _load_input_preview(self, path: Path) -> None:
        try:
            self._orig_image = Image.open(path).convert("RGBA")
            self._redraw_orig_canvas()
            self._log(f"已加载原卡: {path.name} ({self._orig_image.size[0]}x{self._orig_image.size[1]})")
        except Exception as exc:
            self._log(f"[错误] 无法读取图片: {exc}")

    def _redraw_orig_canvas(self) -> None:
        canvas = self._canvases["orig"]
        canvas.delete("all")
        if self._orig_image is None:
            return
        cw = max(1, canvas.winfo_width())
        ch = max(1, canvas.winfo_height())
        iw, ih = self._orig_image.size
        scale = min((cw - 24) / iw, (ch - 24) / ih, 2.0)
        scale = max(0.1, scale)
        nw, nh = int(iw * scale), int(ih * scale)
        ox, oy = (cw - nw) // 2, (ch - nh) // 2
        self._canvas_scale = scale
        self._canvas_offset = (ox, oy)

        disp = self._orig_image.resize((nw, nh), Image.Resampling.LANCZOS)
        photo = ImageTk.PhotoImage(disp)
        self._preview_photos["orig"] = photo
        canvas.create_image(ox, oy, anchor="nw", image=photo)

        # 绘制 window 框参考线 (青色虚线)
        win = splitter.FULL_ART_WINDOW if self._mode.get() == "full_art" else splitter.CLASSIC_WINDOW
        canvas.create_rectangle(
            ox + win[0] * nw,
            oy + win[1] * nh,
            ox + win[2] * nw,
            oy + win[3] * nh,
            outline="#38bdf8",
            width=2,
            dash=(5, 4),
        )
        # 绘制手动印刷保护框 (红色实线)
        for reg in self._manual_regions:
            canvas.create_rectangle(
                ox + reg[0] * nw,
                oy + reg[1] * nh,
                ox + reg[2] * nw,
                oy + reg[3] * nh,
                outline="#ff4d6d",
                width=2,
            )

    def _on_canvas_down(self, event: tk.Event) -> None:
        if self._orig_image is None:
            return
        self._drag_start = (event.x, event.y)
        self._drag_rect_id = self._canvases["orig"].create_rectangle(
            event.x, event.y, event.x, event.y, outline="#ff4d6d", width=2, dash=(3, 2)
        )

    def _on_canvas_drag(self, event: tk.Event) -> None:
        if self._drag_start and self._drag_rect_id is not None:
            self._canvases["orig"].coords(
                self._drag_rect_id, self._drag_start[0], self._drag_start[1], event.x, event.y
            )

    def _on_canvas_up(self, event: tk.Event) -> None:
        if not self._drag_start or self._orig_image is None:
            return
        x0, y0 = self._drag_start
        x1, y1 = event.x, event.y
        self._drag_start = None
        if self._drag_rect_id is not None:
            self._canvases["orig"].delete(self._drag_rect_id)
            self._drag_rect_id = None

        ox, oy = self._canvas_offset
        nw = self._orig_image.width * self._canvas_scale
        nh = self._orig_image.height * self._canvas_scale
        l = max(0.0, min(1.0, (min(x0, x1) - ox) / nw))
        t = max(0.0, min(1.0, (min(y0, y1) - oy) / nh))
        r = max(0.0, min(1.0, (max(x0, x1) - ox) / nw))
        b = max(0.0, min(1.0, (max(y0, y1) - oy) / nh))
        if (r - l) > 0.01 and (b - t) > 0.01:
            self._manual_regions.append((l, t, r, b))
            self._region_label.configure(text=f"手动框选区: {len(self._manual_regions)} 个")
            self._redraw_orig_canvas()

    def _start_split(self) -> None:
        if self._is_running:
            return
        in_str = self._input_path.get().strip()
        if not in_str or not Path(in_str).is_file():
            messagebox.showwarning("提示", "请先选择有效的原始整卡图片！")
            return
        if not self._out_dir.get().strip():
            self._set_tmp_out()

        self._save_config()
        self._is_running = True
        self._run_btn.configure(state=tk.DISABLED, text="正在拆层处理中...")
        self._status_bar.configure(text="正在执行拆层，请稍候...")
        self._log("开始执行拆层流水线...")

        worker = threading.Thread(target=self._run_split_worker, daemon=True)
        worker.start()

    def _run_split_worker(self) -> None:
        try:
            backend = self._backend.get()
            use_gemini_inpaint = self._gemini_inpaint.get()
            bg_mode = "gemini" if use_gemini_inpaint else "mask_only"
            result = splitter.run_pipeline(
                input_path=Path(self._input_path.get().strip()),
                out_dir=Path(self._out_dir.get().strip()),
                mode=self._mode.get(),
                backend=backend,
                gemini_model=self._model.get().strip() or DEFAULT_MODELS[0],
                gemini_inpaint=use_gemini_inpaint,
                bg_mode=bg_mode,
                api_key=self._api_key.get().strip() or None,
                print_regions=self._manual_regions or None,
                auto_print_mask=self._auto_print.get(),
                erase_dilate=int(self._erase_dilate.get()),
                feather=int(self._feather.get()),
                debug=True,
            )
            self.after(0, lambda: self._on_split_done(result))
        except Exception as exc:
            err_msg = str(exc)
            self.after(0, lambda: self._on_split_error(err_msg))

    def _on_split_done(self, result: dict[str, Any]) -> None:
        self._is_running = False
        self._run_btn.configure(state=tk.NORMAL, text="▶ 一键拆层生成")
        self._last_result = result
        meta = result["meta"]
        files = result["files"]
        has_bg = bool(meta.get("background_reconstructed"))
        if has_bg:
            rmse = meta["alignment"]["rmse_rgb_0_255"]
            max_d = meta["alignment"]["max_diff_0_255"]
            self._status_bar.configure(
                text=f"拆层完成！125%画层 {meta['padded_size'][0]}x{meta['padded_size'][1]} | 0°叠图 RMSE={rmse}"
            )
            self._log(f"[完成] 输出至: {result['out_dir']}")
            self._log(f"       0° 叠图误差: RMSE={rmse}, MaxDiff={max_d}")
        else:
            self._status_bar.configure(
                text="已导出主体层与挖空蒙版 (未开启 Banana 3 补绘，未生成模糊伪背景)"
            )
            self._log(f"[完成-待补绘] 输出至: {result['out_dir']}")
            self._log("       已导出 background_masked.png 与 background_hole_mask.png，请用 Banana 3 或外部修图补绘。")

        self._show_result_image("subject", files.get("subject"), checkerboard=True)
        if has_bg:
            self._show_result_image("background", files.get("background"), checkerboard=False)
        else:
            self._show_result_image("background", files.get("background_masked"), checkerboard=True)
        self._show_result_image("print_mask", files.get("print_mask"), checkerboard=False)
        self._show_result_image("composite", files.get("preview_composite"), checkerboard=False)
        self._tabs.select(1)

    def _on_split_error(self, err_msg: str) -> None:
        self._is_running = False
        self._run_btn.configure(state=tk.NORMAL, text="▶ 一键拆层生成")
        self._status_bar.configure(text=f"拆层失败: {err_msg}")
        self._log(f"[错误] {err_msg}")
        messagebox.showerror("拆层失败", err_msg)

    def _show_result_image(self, key: str, path_str: str | None, checkerboard: bool) -> None:
        canvas = self._canvases[key]
        canvas.delete("all")
        if not path_str or not Path(path_str).is_file():
            canvas.create_text(200, 100, text="无对应产物", fill=FG_MUTED, font=("Microsoft YaHei UI", 11))
            return
        img = Image.open(path_str).convert("RGBA")
        cw = max(300, canvas.winfo_width())
        ch = max(300, canvas.winfo_height())
        scale = min((cw - 24) / img.width, (ch - 24) / img.height, 2.0)
        nw, nh = max(1, int(img.width * scale)), max(1, int(img.height * scale))
        disp = img.resize((nw, nh), Image.Resampling.LANCZOS)
        if checkerboard:
            bg = self._make_checkerboard(nw, nh)
            disp = Image.alpha_composite(bg, disp)
        photo = ImageTk.PhotoImage(disp)
        self._preview_photos[key] = photo
        canvas.create_image(cw // 2, ch // 2, anchor="center", image=photo)

    @staticmethod
    def _make_checkerboard(w: int, h: int, cell: int = 12) -> Image.Image:
        board = Image.new("RGBA", (w, h), (42, 46, 56, 255))
        draw = ImageDraw.Draw(board)
        for y in range(0, h, cell):
            for x in range(0, w, cell):
                if ((x // cell) + (y // cell)) % 2 == 1:
                    draw.rectangle((x, y, x + cell - 1, y + cell - 1), fill=(58, 63, 76, 255))
        return board

    def _open_out_dir(self) -> None:
        target = self._out_dir.get().strip()
        if target and Path(target).is_dir():
            os.startfile(target)  # type: ignore[attr-defined]
        else:
            messagebox.showinfo("提示", "输出目录尚未生成。")

    def _run_godot_smoke(self) -> None:
        self._log("正在运行 Godot 视差冒烟测试...")

        def _worker() -> None:
            try:
                proc = subprocess.run(
                    ["godot", "--headless", "--path", str(self.root_dir / "godot"), "--script", "res://tests/card_parallax_smoke.gd"],
                    capture_output=True,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                )
                msg = proc.stdout.strip() or proc.stderr.strip() or f"退出码: {proc.returncode}"
                self.after(0, lambda: self._log(f"[Godot] {msg}"))
            except FileNotFoundError:
                self.after(0, lambda: self._log("[Godot] 未在 PATH 中找到 godot 命令。"))

        threading.Thread(target=_worker, daemon=True).start()

    def _log(self, text: str) -> None:
        self._log_box.insert(tk.END, text + "\n")
        self._log_box.see(tk.END)

    def _load_config(self) -> dict[str, Any]:
        if self.config_path.is_file():
            try:
                return json.loads(self.config_path.read_text(encoding="utf-8"))
            except Exception:
                return {}
        return {}

    def _save_config(self) -> None:
        self.config_path.parent.mkdir(parents=True, exist_ok=True)
        payload = {
            "last_input": self._input_path.get().strip(),
            "last_out_dir": self._out_dir.get().strip(),
            "backend": self._backend.get(),
            "api_key": self._api_key.get().strip(),
            "model": self._model.get().strip(),
            "gemini_inpaint": self._gemini_inpaint.get(),
            "mode": self._mode.get(),
            "auto_print": self._auto_print.get(),
            "erase_dilate": int(self._erase_dilate.get()),
            "feather": int(self._feather.get()),
        }
        self.config_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")


def main() -> int:
    app = ParallaxStudioApp()
    app.mainloop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
