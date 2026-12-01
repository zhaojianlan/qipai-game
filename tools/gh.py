"""通用 GitHub 连接器调用助手（一次性查询用）。

用法:
    python gh.py <tool_name> '<json args>'          # 参数以文件传递，避开 PowerShell 引号问题
    python gh.py <tool_name> @<args.json>          # 从文件读参数（PowerShell 下最稳）
    python gh.py --schema <tool_name>               # 看某个工具的参数结构

使用独立的 _gh_args.json，不与 submit.py / verify_remote.py 抢文件。
"""
import json
import os
import subprocess
import sys

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
ARGS_FILE = os.path.join(TOOLS_DIR, "_gh_args.json")


def call(tool, args):
    with open(ARGS_FILE, "w", encoding="utf-8") as f:
        json.dump(args, f, ensure_ascii=False)
    cmd = ["mcode-tools", "connector", "call", tool, "--args-file", ARGS_FILE]
    out = subprocess.run(
        cmd, capture_output=True, text=True, encoding="utf-8",
        errors="replace", shell=True,
    )
    return out.stdout.strip(), out.stderr.strip(), out.returncode


def main():
    if sys.argv[1] == "--schema":
        out = subprocess.run(
            ["mcode-tools", "connector", "tool", sys.argv[2]],
            capture_output=True, text=True, encoding="utf-8",
            errors="replace", shell=True,
        )
        print(out.stdout or out.stderr)
        return

    tool = sys.argv[1]
    raw = sys.argv[2] if len(sys.argv) > 2 else "{}"
    if raw.startswith("@"):
        with open(raw[1:], "r", encoding="utf-8") as f:
            args = json.load(f)
    else:
        args = json.loads(raw)
    stdout, stderr, code = call(tool, args)
    print(stdout)
    if stderr:
        print("--- stderr ---")
        print(stderr)
    sys.exit(code)


if __name__ == "__main__":
    main()
