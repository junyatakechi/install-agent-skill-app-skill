#!/bin/sh
# スキルのリポジトリを、プロジェクトの .agents/skills/ に置き、.claude/skills から .agents/skills へのリンクを張る。
#
# 使い方:
#   sh scripts/place.sh [-C <プロジェクトのフォルダ>] clone <リポジトリURL>
#   sh scripts/place.sh [-C <プロジェクトのフォルダ>] link <リポジトリ名> <スキル名> [<スキル名>...]
#   sh scripts/place.sh [-C <プロジェクトのフォルダ>] root-link
#   -C を付けなければ、このスキルを置いたプロジェクト（スキルのフォルダの3つ上）を使う。
#
# clone    : リポジトリを .agents/repos/<リポジトリ名> に clone する。
#            SKILL.md が直下にあれば .agents/skills/<リポジトリ名> へ移し、「置いた: .agents/skills/<リポジトリ名>」を出す。
#            SKILL.md が下のフォルダにあれば .agents/repos/ に残し、スキルごとに「候補: <スキル名><TAB><リポジトリの中のパス>」を出す。
#            SKILL.md が1つも無ければ「SKILL.md が無い: .agents/repos/<リポジトリ名>」を出し、終了コード1。
#            置く先（.agents/skills/<リポジトリ名> か .agents/repos/<リポジトリ名>）がすでにあれば、何もせずに「すでにある: <パス>」を出し、終了コード1。
# link     : .agents/repos/<リポジトリ名> の中の、名前が <スキル名> のスキルのフォルダへ、.agents/skills/<スキル名> からリンクを張る。
#            スキルごとに「link: <スキル名>: ok|すでにある|見つからない|失敗」を出す。1つでも ok でなければ終了コード1。
# root-link: .claude/skills から .agents/skills へのリンクを張る。
#            「link: .claude/skills: ok|すでにある|リンクではないものがある|失敗」を出す。ok と、同じ先へのリンクがすでにあるとき以外は終了コード1。
# リンクは、Windows（Git Bash）ではジャンクション、ほかの OS ではシンボリックリンクにする。
# どのコマンドも、すでにあるファイル・フォルダ・リンクを消さず、上書きしない。
set -u

usage() {
  echo "使い方: sh scripts/place.sh [-C <プロジェクトのフォルダ>] clone <URL> | link <リポジトリ名> <スキル名>... | root-link" >&2
  exit 2
}

skill=$(cd "$(dirname "$0")/.." && pwd)
project="$skill/../../.."
if [ "${1:-}" = "-C" ]; then
  [ $# -ge 2 ] || usage
  project=$2
  shift 2
fi
[ $# -ge 1 ] || usage
if [ ! -d "$project" ]; then
  echo "プロジェクトのフォルダがありません: $project" >&2
  exit 1
fi
project=$(cd "$project" && pwd)
cmd=$1
shift

# リンクを張る。$1: リンクを置くパス、$2: リンク先の絶対パス、$3: ほかの OS で使う相対のリンク先
make_link() {
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*)
      # Windows はジャンクションにする。管理者権限も開発者モードも要らない。
      # Git Bash が /c や /J をパスに書き換えないよう、MSYS_NO_PATHCONV を立てる
      MSYS_NO_PATHCONV=1 cmd /c mklink /J "$(cygpath -w "$1")" "$(cygpath -w "$2")" > /dev/null
      ;;
    *)
      ln -s "$3" "$1"
      ;;
  esac
  [ -d "$1" ]
}

# リポジトリの中で SKILL.md を持つフォルダを、リポジトリからの相対パスで並べる。.git の中は見ない
skill_dirs() {
  (cd "$1" && find . -path ./.git -prune -o -name SKILL.md -type f -print) | sed -e 's|^\./||' -e 's|/\{0,1\}SKILL\.md$||' | sort
}

case "$cmd" in
  clone)
    [ $# -eq 1 ] || usage
    url=$1
    repo=$(basename "$url" .git)
    case "$repo" in
      ""|.*|_archived) echo "使えないリポジトリ名です: $repo" >&2; exit 1 ;;
    esac
    for target in "$project/.agents/skills/$repo" "$project/.agents/repos/$repo"; do
      if [ -e "$target" ] || [ -L "$target" ]; then
        echo "すでにある: ${target#$project/}"
        exit 1
      fi
    done
    mkdir -p "$project/.agents/skills" "$project/.agents/repos" || exit 1
    # 認証が要るときに、入力待ちで止まらないようにする
    GIT_TERMINAL_PROMPT=0
    export GIT_TERMINAL_PROMPT
    if ! git clone --quiet "$url" "$project/.agents/repos/$repo" < /dev/null; then
      echo "clone: $repo: 失敗"
      exit 1
    fi
    if [ -f "$project/.agents/repos/$repo/SKILL.md" ]; then
      mv "$project/.agents/repos/$repo" "$project/.agents/skills/$repo" || exit 1
      rmdir "$project/.agents/repos" 2> /dev/null
      echo "置いた: .agents/skills/$repo"
      exit 0
    fi
    dirs=$(skill_dirs "$project/.agents/repos/$repo")
    if [ -z "$dirs" ]; then
      echo "SKILL.md が無い: .agents/repos/$repo"
      exit 1
    fi
    printf '%s\n' "$dirs" | while IFS= read -r d; do
      printf '候補: %s\t%s\n' "$(basename "$d")" "$d"
    done
    echo "clone: .agents/repos/$repo"
    ;;

  link)
    [ $# -ge 2 ] || usage
    repo=$1
    shift
    base="$project/.agents/repos/$repo"
    if [ ! -d "$base" ]; then
      echo "リポジトリがありません: .agents/repos/$repo" >&2
      exit 1
    fi
    dirs=$(skill_dirs "$base")
    status=0
    for name in "$@"; do
      dst="$project/.agents/skills/$name"
      if [ -e "$dst" ] || [ -L "$dst" ]; then
        echo "link: $name: すでにある"
        status=1
        continue
      fi
      rel=$(printf '%s\n' "$dirs" | while IFS= read -r d; do [ "$(basename "$d")" = "$name" ] && echo "$d"; done | head -n 1)
      if [ -z "$rel" ]; then
        echo "link: $name: 見つからない"
        status=1
        continue
      fi
      if make_link "$dst" "$base/$rel" "../repos/$repo/$rel"; then
        echo "link: $name: ok"
      else
        echo "link: $name: 失敗"
        status=1
      fi
    done
    exit $status
    ;;

  root-link)
    [ $# -eq 0 ] || usage
    mkdir -p "$project/.agents/skills" "$project/.claude" || exit 1
    dst="$project/.claude/skills"
    if [ -e "$dst" ] || [ -L "$dst" ]; then
      if [ -L "$dst" ] && [ "$(cd "$dst" 2> /dev/null && pwd -P)" = "$(cd "$project/.agents/skills" && pwd -P)" ]; then
        echo "link: .claude/skills: すでにある"
        exit 0
      fi
      echo "link: .claude/skills: リンクではないものがある"
      exit 1
    fi
    if make_link "$dst" "$project/.agents/skills" "../.agents/skills"; then
      echo "link: .claude/skills: ok"
    else
      echo "link: .claude/skills: 失敗"
      exit 1
    fi
    ;;

  *)
    usage
    ;;
esac
