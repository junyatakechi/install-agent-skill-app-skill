#!/bin/sh
# スキルのリポジトリを、プロジェクトの .agents/skills/ に置き、.claude/skills から .agents/skills へのリンクを張る。
#
# 使い方:
#   sh scripts/place.sh [-C <プロジェクトのフォルダ>] clone <リポジトリURL>
#   sh scripts/place.sh [-C <プロジェクトのフォルダ>] link <リポジトリ名> <スキル名> [<スキル名>...]
#   sh scripts/place.sh [-C <プロジェクトのフォルダ>] deps [<スキル名>...]
#   sh scripts/place.sh [-C <プロジェクトのフォルダ>] root-link
#   -C を付けなければ、このスキルを置いたプロジェクト（スキルのフォルダの3つ上）を使う。
#
# clone    : SKILL.md がリポジトリの直下にあるかを先に調べ、置き場へ直接 clone する。
#            直下にあれば .agents/skills/<リポジトリ名> に clone し、「置いた: .agents/skills/<リポジトリ名>」を出す。
#            直下に無ければ .agents/repos/<リポジトリ名> に clone し、スキルごとに「候補: <スキル名><TAB><リポジトリの中のパス>」を出す。
#            SKILL.md が1つも無ければ「SKILL.md が無い: .agents/repos/<リポジトリ名>」を出し、終了コード1。
#            置く先（.agents/skills/<リポジトリ名> か .agents/repos/<リポジトリ名>）がすでにあれば、何もせずに「すでにある: <パス>」を出し、終了コード1。
# link     : .agents/repos/<リポジトリ名> の中の、名前が <スキル名> のスキルのフォルダへ、.agents/skills/<スキル名> からリンクを張る。
#            スキルごとに「link: <スキル名>: ok|張り直した|すでにある|開けない|見つからない|管理者権限が無い|失敗」を出す。1つでも ok か張り直したでなければ終了コード1。
# deps     : .agents/skills/ にあるスキルの SKILL.md の metadata.dependencies を依存先の先まで辿り、まだ無いスキルを置く。
#            スキル名を付けなければ、.agents/skills/ にあるすべてのスキルから辿る。
#            .agents/skills/<リポジトリ名>/SKILL.md か .agents/repos/<リポジトリ名> があれば、すでに置いてあるとみなす。
#            無ければ https://github.com/<所有者>/<リポジトリ名>.git を clone と同じように置き、clone と同じ行を出す。
#            名前が -app-skill・-logic-skill で終わらないもの（外部スキル）は、.agents/repos/ に clone し、「置いた: .agents/repos/<リポジトリ名>」を出す。
#            足りないものが無ければ「deps: 足りないスキルは無い」を出す。渡したスキルが無ければ「deps: <スキル名>: 見つからない」を出す。
#            置けないものがあっても残りを続け、1つでもあれば終了コード1。依存の版の範囲は見ない。
# root-link: .claude/skills から .agents/skills へのリンクを張る。
#            「link: .claude/skills: ok|張り直した|すでにある|開けない|リンクではないものがある|管理者権限が無い|失敗」を出す。ok・張り直した・すでにある以外は終了コード1。
# リンクは、Windows（Git Bash）ではジャンクション、ほかの OS ではシンボリックリンクにする。
# Windows では、リンクを必ず管理者権限で張る。権限の無いシェルでは、リンクを張る所だけを管理者権限に上げる。上げられなければ、張らずに「管理者権限が無い」を出す。
# 権限の無いまま張ると、そのPCへSSHでつないだセッションから開けないリンクになる。
# どのコマンドも、すでにあるファイル・フォルダ・リンクを消さず、上書きしない。
# ただし、リンク先が同じなのに Windows のプログラムから開けないリンクだけは、新しいリンクが開けることを確かめてから入れ替える。
set -u

usage() {
  echo "使い方: sh scripts/place.sh [-C <プロジェクトのフォルダ>] clone <URL> | link <リポジトリ名> <スキル名>... | deps [<スキル名>...] | root-link" >&2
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
# 管理者権限に上げられなければ、張らずに3を返す。ほかの失敗は3以外を返す
make_link() {
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*)
      # Windows はジャンクションにする
      junction "$1" "$2" || return
      ;;
    *)
      ln -s "$3" "$1"
      ;;
  esac
  opens "$1"
}

# リンクの先を開けるか。$1: リンクのパス
# Git Bash の [ -d ] と cd は、リンクを自分で辿るので、Windows が開かせないリンクも開けると答える。Windows のコマンドで確かめる
opens() {
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) MSYS_NO_PATHCONV=1 cmd /c cd /d "$(cygpath -w "$1")" > /dev/null 2>&1 ;;
    *) [ -d "$1" ] ;;
  esac
}

# $1 が $2 へのリンクか
links_to() {
  [ -L "$1" ] && [ "$(cd "$1" 2> /dev/null && pwd -P)" = "$(cd "$2" && pwd -P)" ]
}

# リンク先が同じなのに開けないリンクを張り直す。引数と返す値は make_link と同じ。新しいリンクも開けなければ、元のまま残して失敗を返す
relink() {
  tmp="$1.new"
  if [ -e "$tmp" ] || [ -L "$tmp" ]; then return 1; fi
  make_link "$tmp" "$2" "$3" || {
    code=$?
    [ -L "$tmp" ] && remove_link "$tmp"
    return $code
  }
  remove_link "$1" && mv "$tmp" "$1" && opens "$1"
}

# リンクだけを消す。rmdir は中身のあるフォルダを消さないので、リンク先は残る
remove_link() {
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) MSYS_NO_PATHCONV=1 cmd /c rmdir "$(cygpath -w "$1")" ;;
    *) rm "$1" ;;
  esac
}

# 管理者権限で mklink を動かし、ジャンクションを1つ張る。$1: リンクを置くパス、$2: リンク先の絶対パス
# 管理者権限で動いていなければ、mklink だけを管理者権限に上げる。上げられなければ3を返す。PCの設定によっては、上げるときに Windows の確認画面が出る
# 管理者権限かは、whoami /groups の整合性レベルでは見分けられない。管理者権限を外しても、高いまま残ることがある
# 上げるのに成功しても権限が付いていないことがあるので、張る直前に、管理者権限でしか動かない fltmc で確かめる
junction() {
  PLACE_LINK=$(cygpath -w "$1") PLACE_TARGET=$(cygpath -w "$2") \
    "$(cygpath -S)/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -NonInteractive -Command '
      $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
      if ($me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { $how = @{ NoNewWindow = $true } }
      else { $how = @{ Verb = "RunAs"; WindowStyle = "Hidden" } }
      $line = "/c ($env:SystemRoot\System32\fltmc.exe >nul 2>&1 || exit 3) & mklink /J `"$env:PLACE_LINK`" `"$env:PLACE_TARGET`""
      try { $p = Start-Process -FilePath $env:ComSpec -ArgumentList $line -Wait -PassThru -ErrorAction Stop @how }
      catch { exit 3 }
      exit $p.ExitCode
    ' > /dev/null 2>&1 < /dev/null
}

# make_link・relink が返した値を、出力の言葉にする。$1: 返した値、$2: 管理者権限のほかの失敗のときの言葉
failure() {
  if [ "$1" -eq 3 ]; then echo "管理者権限が無い"; else echo "$2"; fi
}

# リポジトリの中で SKILL.md を持つフォルダを、リポジトリからの相対パスで並べる。.git の中は見ない
skill_dirs() {
  (cd "$1" && find . -path ./.git -prune -o -name SKILL.md -type f -print) | sed -e 's|^\./||' -e 's|/\{0,1\}SKILL\.md$||' | sort
}

# リポジトリを置き場へ直接 clone する。$1: URL、$2: 置き場（skills か repos）、$3: リポジトリ名
# clone してから別のフォルダへ移さない。Windows では、.git をほかのプログラムが開いていると、移動が Permission denied で失敗する
fetch() {
  mkdir -p "$project/.agents/skills" "$project/.agents/$2" || return 1
  # 認証が要るときに、入力待ちで止まらないようにする
  if ! GIT_TERMINAL_PROMPT=0 git clone --quiet "$1" "$project/.agents/$2/$3" < /dev/null; then
    rmdir "$project/.agents/repos" 2> /dev/null
    echo "clone: $3: 失敗"
    return 1
  fi
}

# SKILL.md がリポジトリの直下にあれば skills、無ければ repos を出す。$1: URL
# 一時フォルダに最新のcommitのファイル名だけを取って調べる。読めないリポジトリなら失敗を返す
place_for() {
  tmp=$(mktemp -d) || return 1
  if GIT_TERMINAL_PROMPT=0 git clone --quiet --bare --depth 1 --filter=blob:none "$1" "$tmp/repo.git" < /dev/null &&
    files=$(git -C "$tmp/repo.git" ls-tree --name-only HEAD); then
    if printf '%s\n' "$files" | grep -qx 'SKILL\.md'; then echo skills; else echo repos; fi
    found=0
  else
    found=1
  fi
  rm -rf "$tmp"
  return $found
}

# SKILL.md の metadata.dependencies を、1行に1つの <所有者>/<リポジトリ名> で並べる
dependencies() {
  awk '
    { sub(/\r$/, "") }
    /^---$/ { if (++n == 2) exit; next }
    /^ *[A-Za-z_-]+:( |$)/ { on = ($1 == "dependencies:") }
    n == 1 && on
  ' "$1" | tr -s ", \"'" '\n\n\n\n' | sed -n 's|^github:\([^/@]*/[^/@]*\)@.*|\1|p'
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
    if ! place=$(place_for "$url"); then
      echo "clone: $repo: 失敗"
      exit 1
    fi
    fetch "$url" "$place" "$repo" || exit 1
    if [ "$place" = skills ]; then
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
      rel=$(printf '%s\n' "$dirs" | while IFS= read -r d; do [ "$(basename "$d")" = "$name" ] && echo "$d"; done | head -n 1)
      if [ -e "$dst" ] || [ -L "$dst" ]; then
        if [ -n "$rel" ] && links_to "$dst" "$base/$rel" && ! opens "$dst"; then
          if relink "$dst" "$base/$rel" "../repos/$repo/$rel"; then
            echo "link: $name: 張り直した"
            continue
          else
            echo "link: $name: $(failure $? 開けない)"
          fi
        else
          echo "link: $name: すでにある"
        fi
        status=1
        continue
      fi
      if [ -z "$rel" ]; then
        echo "link: $name: 見つからない"
        status=1
        continue
      fi
      if make_link "$dst" "$base/$rel" "../repos/$repo/$rel"; then
        echo "link: $name: ok"
      else
        echo "link: $name: $(failure $? 失敗)"
        status=1
      fi
    done
    exit $status
    ;;

  deps)
    if [ $# -eq 0 ]; then
      for file in "$project"/.agents/skills/*/SKILL.md; do
        name=$(basename "$(dirname "$file")")
        [ -f "$file" ] && [ "$name" != "_archived" ] && set -- "$@" "$name"
      done
    fi
    seen=" "
    missing=0
    status=0
    # 引数の並びを、これから依存を読むスキルの列として使う
    while [ $# -gt 0 ]; do
      name=$1
      shift
      case "$seen" in *" $name "*) continue ;; esac
      seen="$seen$name "
      if [ ! -f "$project/.agents/skills/$name/SKILL.md" ]; then
        echo "deps: $name: 見つからない"
        status=1
        continue
      fi
      for dep in $(dependencies "$project/.agents/skills/$name/SKILL.md"); do
        repo=${dep#*/}
        case "$seen" in *" $repo "*) continue ;; esac
        if [ ! -f "$project/.agents/skills/$repo/SKILL.md" ] && [ ! -d "$project/.agents/repos/$repo" ]; then
          missing=1
          case "$repo" in
            *-app-skill|*-logic-skill)
              sh "$skill/scripts/place.sh" -C "$project" clone "https://github.com/$dep.git" || status=1
              ;;
            .*|_archived)
              echo "使えないリポジトリ名です: $repo" >&2
              status=1
              ;;
            *)
              if fetch "https://github.com/$dep.git" repos "$repo"; then echo "置いた: .agents/repos/$repo"; else status=1; fi
              ;;
          esac
        fi
        if [ -f "$project/.agents/skills/$repo/SKILL.md" ]; then
          set -- "$@" "$repo"
        else
          seen="$seen$repo "
        fi
      done
    done
    [ $missing -eq 0 ] && [ $status -eq 0 ] && echo "deps: 足りないスキルは無い"
    exit $status
    ;;

  root-link)
    [ $# -eq 0 ] || usage
    mkdir -p "$project/.agents/skills" "$project/.claude" || exit 1
    dst="$project/.claude/skills"
    if [ -e "$dst" ] || [ -L "$dst" ]; then
      if links_to "$dst" "$project/.agents/skills"; then
        if opens "$dst"; then
          echo "link: .claude/skills: すでにある"
          exit 0
        fi
        if relink "$dst" "$project/.agents/skills" "../.agents/skills"; then
          echo "link: .claude/skills: 張り直した"
          exit 0
        else
          echo "link: .claude/skills: $(failure $? 開けない)"
          exit 1
        fi
      fi
      echo "link: .claude/skills: リンクではないものがある"
      exit 1
    fi
    if make_link "$dst" "$project/.agents/skills" "../.agents/skills"; then
      echo "link: .claude/skills: ok"
    else
      echo "link: .claude/skills: $(failure $? 失敗)"
      exit 1
    fi
    ;;

  *)
    usage
    ;;
esac
