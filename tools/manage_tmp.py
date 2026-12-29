"""CCG 临时任务管理。默认只预览，清理范围限于本工具登记并已结束的任务。"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import time


ROOT = Path(__file__).resolve().parents[1] / "tmp"
GROUPS = ("package", "tests", "render", "experiments", "cache", "logs")
MARKER = ".ccg-task.json"
GIB = 1024 ** 3
DAY = 86400


def check_path(path: Path) -> None:
    info = path.lstat()
    if stat.S_ISLNK(info.st_mode) or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT:
        raise ValueError(f"跳过链接或挂载目录 {path}")
    if path.is_dir() and path.is_mount():
        raise ValueError(f"跳过挂载目录 {path}")


def inspect_tree(path: Path) -> int:
    check_path(path)
    if path.name in (".git", ".keep", ".ccg-active", "export_credentials.cfg") or path.suffix.lower() in (
        ".dpapi", ".p12", ".pfx", ".keystore", ".jks", ".pem", ".key"
    ):
        raise ValueError(f"需要人工核对 {path}")
    if path.is_dir():
        return sum(inspect_tree(child) for child in path.iterdir())
    return path.stat().st_size


def task_path(name: str) -> Path:
    group, _, task = name.partition("/")
    if group not in GROUPS or not re.fullmatch(r"[\w-][\w.-]{0,119}", task) or task.endswith("."):
        raise ValueError("任务路径必须为 分类/任务名，例如 tests/preview-1")
    if group == "package" and not re.fullmatch(r"[1-9][0-9]*", task):
        raise ValueError("打包任务使用正整数构建号")
    folder = ROOT / group
    if folder.exists():
        check_path(folder)
    path = folder / task
    if path.exists():
        check_path(path)
    if path.resolve() != path or not path.is_relative_to(ROOT):
        raise ValueError(f"路径越界 {path}")
    return path


def read_state(path: Path) -> dict:
    marker = path / MARKER
    check_path(marker)
    data = json.loads(marker.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or data.get("task") != path.relative_to(ROOT).as_posix():
        raise ValueError(f"标记与目录不匹配 {path}")
    if data.get("state") not in ("active", "done", "failed") or not isinstance(data.get("time"), int):
        raise ValueError(f"无法识别任务状态 {path}")
    return data


def verify_delivery(build: str) -> None:
    """Only release the working copy after all three archived files match the manifest."""
    manifests = list((ROOT.parent / "builds").glob(f"*/{build}/manifest.json"))
    if len(manifests) != 1:
        raise ValueError(f"构建 {build} 缺少唯一的交付清单，保留打包现场")
    manifest = manifests[0]
    data = json.loads(manifest.read_text(encoding="utf-8-sig"))
    if str(data["build_number"]) != build or data["version"] != manifest.parent.parent.name:
        raise ValueError("交付版本或构建号不匹配")
    required = {"web": ".html", "windows": ".msi", "android": ".apk"}
    for item in data["artifacts"]:
        filename = item["filename"]
        file = manifest.parent / filename
        if file.name != filename or file.suffix != required.pop(item["platform"], None):
            raise ValueError(f"意外的交付文件 {filename}")
        check_path(file)
        with file.open("rb") as stream:
            digest = hashlib.file_digest(stream, "sha256").hexdigest()
        if file.stat().st_size != item["bytes"] or digest != item["sha256"].lower():
            raise ValueError(f"交付文件校验失败 {filename}")
    if required:
        raise ValueError(f"交付不完整，缺少 {list(required)}")


def set_state(path: Path, state: str) -> None:
    if state == "active":
        path.mkdir(parents=True, exist_ok=False)
    elif read_state(path)["state"] != "active":
        raise ValueError(f"只能结束活动任务 {path}")
    if state == "done" and path.parent.name == "package":
        verify_delivery(path.name)
    record = {"task": path.relative_to(ROOT).as_posix(), "state": state, "time": int(time.time())}
    pending = path / f"{MARKER}.{os.getpid()}.pending"
    with pending.open("x", encoding="utf-8") as stream:
        json.dump(record, stream)
    pending.replace(path / MARKER)


def sweep(apply: bool) -> None:
    total = 0
    incomplete = False
    candidates = []
    now = time.time()
    for folder in ROOT.iterdir():
        if folder.name == ".gdignore":
            continue
        if folder.name not in GROUPS:
            print(f"保留未登记目录或文件 {folder.name}")
            total += inspect_tree(folder)
            continue
        check_path(folder)
        for path in folder.iterdir():
            try:
                try:
                    size = inspect_tree(path)
                except FileNotFoundError:
                    # Godot renames temporary imports while a build is active.
                    size = inspect_tree(path)
                total += size
                if not path.is_dir() or not (path / MARKER).is_file():
                    print(f"保留未登记项 {path.relative_to(ROOT)}")
                    continue
                state = read_state(path)
                if state["state"] == "active":
                    print(f"保留活动任务 {state['task']}")
                    continue
                category = folder.name
                if state["state"] == "failed":
                    days = 3
                elif category in ("logs", "experiments", "cache"):
                    days = 7
                else:
                    days = 0
                if now >= state["time"] + days * DAY:
                    candidates.append((0, state["time"], path, state, size))
                elif category == "cache" and state["state"] == "done":
                    candidates.append((1, state["time"], path, state, size))
            except (OSError, ValueError) as exc:
                incomplete = True
                print(f"保留 {path.name}，{exc}", file=sys.stderr)
    if total >= 5 * GIB:
        print("达到 5 GiB 清理阈值，优先处理到期任务和已关闭的缓存")
    elif total >= 3 * GIB:
        print(f"空间提醒：tmp 已占用 {total / GIB:.2f} GiB")
    freed = 0
    for cache, _, path, state, size in sorted(candidates):
        if cache and total - freed <= GIB:
            break
        print("清理" if apply else "可清理", state["task"], size, "bytes")
        if apply:
            if task_path(state["task"]) != path or read_state(path) != state or inspect_tree(path) != size:
                raise ValueError(f"任务在检查时发生变化，保留 {path}")
            shutil.rmtree(path)
        freed += size
    estimate = "bytes，统计不完整，清理后至少" if incomplete else "bytes，清理后约"
    print("已回收" if apply else "预计回收", freed, estimate, total - freed, "bytes")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action")
    actions.add_parser("clean").add_argument("--apply", action="store_true")
    for name in ("start", "finish", "fail", "run"):
        action = actions.add_parser(name)
        action.add_argument("task")
        if name == "run":
            action.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    check_path(ROOT)
    if not (ROOT / ".gdignore").is_file():
        raise ValueError("缺少工作区 tmp/.gdignore")
    if args.action in (None, "clean"):
        sweep(getattr(args, "apply", False))
        return 0
    path = task_path(args.task)
    if args.action == "run" and not args.command:
        parser.error("run 需要指定命令")
    if args.action in ("start", "run"):
        sweep(True)
        set_state(path, "active")
        print(path, flush=True)
        if args.action == "start":
            return 0
    result = 0
    if args.action == "run":
        env = dict(os.environ, CCG_TMP_TASK=str(path))
        try:
            result = subprocess.run(args.command, env=env, check=False).returncode
        except OSError:
            set_state(path, "failed")
            raise
    set_state(path, "failed" if result or args.action == "fail" else "done")
    sweep(True)
    return result


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(str(error))
