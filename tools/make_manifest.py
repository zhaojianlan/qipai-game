"""生成 GitHub 提交清单（manifest）。

清单格式：[{"path": "仓库内路径", "local": "本地绝对路径"}, ...]

扫描范围：整个工程根目录，按排除规则过滤后全部纳入。
排除规则模拟 .gitignore 里与"构建产物 / 机器相关"相关的部分，
保证提交进去的是**源码**而不是中间产物。

用法:
    python make_manifest.py            # -> tools/manifest.json
    python make_manifest.py out.json
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 目录名黑名单：构建产物 / 依赖缓存 / IDE
SKIP_DIRS = {
    ".dart_tool", ".gradle", ".hvigor", ".idea", ".vscode", "build",
    "node_modules", "oh_modules", ".cxx", ".preview", ".test",
    ".git", "__pycache__", "dist",
    "tmp",  # 构建/提交过程的临时日志与 pid 文件
    "android-sdk", "flutter-sdk", "flutter", "flutter_flutter_ohos",
    # 美术的二进制原图目录（仓库里走 base64 文本通道：assets/art_b64/）
    "art", "art_opt",
}

# 文件名黑名单
SKIP_FILES = {
    "local.properties", "package.json", "package-lock.json",
    "oh-package-lock.json5", "_args.json", "_verify_args.json",
    "_gh_args.json", "del_test.json", "_fix_const.py",
    "_bg_args.json", "_sync_args.json",
}

# 文件名前缀黑名单
SKIP_FILE_PREFIX = (
    "char_batch",   # 出图请求：带 1 小时就过期的临时签名 URL
)

# 文件后缀黑名单
SKIP_SUFFIX = (".log", ".err", ".iml", ".pyc", ".zip", ".apk", ".hap", ".aab", ".so", ".dll", ".exe")

# 这些前缀整体排除（本地 SDK / 大文件 / 临时清单）
SKIP_PATH_PREFIX = (
    "assets/art/",       # 美术原图（仓库里是 assets/art_b64/）
    "assets/art_opt/",
    "tools/android-sdk",
    "tools/flutter-sdk",
    "tools/dl",
    "tools/manifest",    # 提交清单本身是临时产物
    "manifest",          # 根目录残留的旧清单（manifest3.json 等）
    # GitHub App token 没有 workflows 权限，往 .github/workflows/ 写文件一律 403
    # （Contents API 和 git data API 都试过）。工作流文件留在本地仓库里，
    # 用户用自己的 git 凭据 push 时会正常带上；只是连接器提交不了。
    ".github/",
)


def skip_dir(rel):
    parts = rel.split(os.sep)
    return any(p in SKIP_DIRS for p in parts)


def skip_file(rel, name):
    if name in SKIP_FILES:
        return True
    # 文件名前缀黑名单（出图请求里带临时签名 URL，一次性载荷）
    if any(name.startswith(p) for p in SKIP_FILE_PREFIX):
        return True
    if name.lower().endswith(SKIP_SUFFIX):
        return True
    norm = rel.replace(os.sep, "/")
    return any(norm.startswith(p) for p in SKIP_PATH_PREFIX)


def main():
    out_path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "tools", "manifest.json")
    items = []

    for dirpath, dirnames, filenames in os.walk(ROOT):
        rel_dir = os.path.relpath(dirpath, ROOT)
        if rel_dir != "." and skip_dir(rel_dir):
            dirnames[:] = []
            continue
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for name in filenames:
            rel = os.path.normpath(os.path.join(rel_dir, name)) if rel_dir != "." else name
            if skip_file(rel, name):
                continue
            full = os.path.join(dirpath, name)
            # 只收文本文件（二进制走 base64 通道）
            try:
                with open(full, "r", encoding="utf-8") as f:
                    f.read()
            except (UnicodeDecodeError, OSError):
                continue
            items.append({
                "path": rel.replace(os.sep, "/"),
                "local": full,
            })

    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(items, f, ensure_ascii=False, indent=2)
    print(f"{len(items)} files -> {out_path}")


if __name__ == "__main__":
    main()
