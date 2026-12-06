# install-agent-skill-app-skill

スキルのリポジトリを、プロジェクトの `.agents/skills/` に置き、`.claude/skills` からリンクを張って、Claude Code と Codex のどちらでも同じファイルのまま使えるようにするアプリケーションスキル。
claude.ai のスキルとプラグインを Claude Code に読ませない設定も、足りなければ足す。

## 必要なもの

- Claude Code か Codex（[Claude Code](https://docs.claude.com/en/docs/claude-code/overview)・[Codex](https://developers.openai.com/codex)）
- `git`
- `sh`（WindowsではGit Bash）
- `uv`（Python 3.11 以上）
- `SKILL.md` の frontmatter の `metadata.dependencies` に書いてある依存するスキル

## インストール

プロジェクトのフォルダで、Claude Code では `.claude/skills/` に、Codex では `.agents/skills/` にクローンする。

```bash
git clone https://github.com/junyatakechi/install-agent-skill-app-skill.git .claude/skills/install-agent-skill-app-skill
```

Codex では、`.claude/skills/` を `.agents/skills/` に替えてクローンする。

## セットアップ

1. 依存するスキルを、このスキルと同じ `skills/` フォルダに並べて置く。
2. 非公開のリポジトリのスキルを置くなら、gitの認証を済ませる（例：`gh auth login`）。

## 使い方

スキル名と、置きたいスキルのリポジトリURLを指定して呼ぶ。指名しないと、このスキルは読み込まれない。Codex では、`/` を `$` に替えて指名する。

```
/install-agent-skill-app-skill https://github.com/<user>/<skill-1>.git
```
