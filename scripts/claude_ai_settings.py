# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""~/.claude/settings.json に、claude.ai のスキルとプラグインを Claude Code に読ませない設定があるかを調べ、無いものを足す。

呼び方:
  uv run scripts/claude_ai_settings.py check [--plugin <プラグイン名>]...
  uv run scripts/claude_ai_settings.py apply [--plugin <プラグイン名>]...

足す項目:
  - syncClaudeAiSkills: false
  - syncClaudeAiPlugins: false
  - enabledPlugins に、--plugin ごとに "<プラグイン名>@inline": false

check : 何も書き換えず、{"ファイル": <パス>, "足す項目": [...], "ぶつかる項目": [...]} を JSON で返す。
apply : 足す項目だけを足し、ほかのキーと値は変えない。ぶつかる項目（同じキーが false 以外）は書き換えない。
        {"ファイル", "足した項目", "ぶつかる項目"} を JSON で返す。
ファイルが無ければ、apply で作る。JSON として読めなければ、何もせずに終了コード1を返す。
"""
import argparse
import json
import pathlib
import sys

PATH = pathlib.Path.home() / ".claude" / "settings.json"
SYNC_KEYS = ("syncClaudeAiSkills", "syncClaudeAiPlugins")


def load():
    if not PATH.exists():
        return {}
    text = PATH.read_text(encoding="utf-8")
    return json.loads(text) if text.strip() else {}


def plan(data, plugins):
    add, conflict = [], []
    for key in SYNC_KEYS:
        if key not in data:
            add.append(key)
        elif data[key] is not False:
            conflict.append(f"{key}: {json.dumps(data[key])}")
    enabled = data.get("enabledPlugins", {})
    if not isinstance(enabled, dict):
        conflict.append("enabledPlugins: オブジェクトではない")
        return add, conflict
    for name in plugins:
        key = f"{name}@inline"
        if key not in enabled:
            add.append(f"enabledPlugins.{key}")
        elif enabled[key] is not False:
            conflict.append(f"enabledPlugins.{key}: {json.dumps(enabled[key])}")
    return add, conflict


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["check", "apply"])
    parser.add_argument("--plugin", action="append", default=[])
    args = parser.parse_args()
    try:
        data = load()
    except (ValueError, OSError) as e:
        print(f"読めません: {PATH}: {e}", file=sys.stderr)
        return 1
    if not isinstance(data, dict):
        print(f"オブジェクトではありません: {PATH}", file=sys.stderr)
        return 1
    add, conflict = plan(data, args.plugin)
    if args.command == "check":
        out = {"ファイル": str(PATH), "足す項目": add, "ぶつかる項目": conflict}
    else:
        for item in add:
            if item.startswith("enabledPlugins."):
                data.setdefault("enabledPlugins", {})[item[len("enabledPlugins."):]] = False
            else:
                data[item] = False
        if add:
            PATH.parent.mkdir(parents=True, exist_ok=True)
            PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
        out = {"ファイル": str(PATH), "足した項目": add, "ぶつかる項目": conflict}
    sys.stdout.write(json.dumps(out, ensure_ascii=False) + "\n")
    return 0


sys.exit(main())
