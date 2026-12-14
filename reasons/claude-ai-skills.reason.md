---
sources:
  S1:
    name: "Claude CodeとCodexのプロジェクトフォルダ共通化"
    url: "https://app.notion.com/p/42df2fd6925e81a4bd6eeab5fa13186a"
    checked: "2026-12-05"
---

# claude.ai のスキルを読ませないの理由

[判断ファイル](../references/claude-ai-skills.md)

## 答え方の理由

### 0. 判断全体

1. （根拠）作成者が、個人の中核判断に依存せずに使えるよう、このスキルに写して切り離すと決めた。元は `agent-operation-jayt-core-logic-skill` の `claude-ai-skills.md`。（決定日：2026-12-14）
2. （知見）元の文書の「2-4. claude.ai のスキルとプラグインを読ませない」を写した。（出典：S1）

### 1. claude.ai のスキルとプラグインは、Claude Code に読ませない

1. （知見）読ませると、使わないスキルの description まで毎ターン文脈に載る。止めても claude.ai の側は変わらず、claude.ai では今までどおり使える。（出典：S1）
2. （原因）claude.ai だけで使うつもりで作ったスキルが、Claude Code のスキルの一覧にも出ていた。（発生日：2026-11-24）

### 2. 読ませないための設定は、ユーザー全体の `~/.claude/settings.json` に書き、プロジェクトの設定に書かない

1. （知見）`syncClaudeAiSkills` と `syncClaudeAiPlugins` は、プロジェクトの `.claude/settings.json` に書いても読まれない。設定ファイルはプロジェクトの親フォルダを辿らないので、すべてのプロジェクトに効かせるには `~/.claude/settings.json` に置く。（出典：S1）

### 3. 読ませないための設定は、Claude Desktop 用とターミナル用の2種類を両方書く

1. （知見）`enabledPlugins` は Claude Desktop が渡すプラグインを止め、ターミナルで同期されるスキルは止めない。`syncClaudeAiSkills` と `syncClaudeAiPlugins` は、その逆。ワイルドカード・`skillOverrides`・`permissions.deny` では、Claude Desktop が渡すプラグインは止まらなかった。（出典：S1）
2. （原因）`syncClaudeAiSkills` を `false` にしても、Claude Desktop ではスキルが消えなかった。（発生日：2026-11-24）

### 4. Claude Code の版が上がったら、止まるかを確かめ直す

1. （知見）止まるかどうかは、内部の作りによる。（出典：S1）

## 判断定数の理由

なし
