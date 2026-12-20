#!/bin/bash
# mise-managed tools (non-interactive contexts do not run mise activate)
export PATH="${MISE_DATA_DIR:-$HOME/.local/share/mise}/shims:$PATH"
# stdin から JSON を読み込む
INPUT=$(cat)

FILE_PATH=$(echo "$INPUT" | python3 -c "
import sys, json
data = json.load(sys.stdin)
print(data.get('tool_input', {}).get('file_path', ''))
")

if [[ "$FILE_PATH" != *.lua ]]; then
	exit 0
fi

command -v stylua >/dev/null 2>&1 || exit 0

if ! stylua "$FILE_PATH" 2>&1; then
	echo "[stylua] fail: $FILE_PATH" >&2
	exit 1
fi
