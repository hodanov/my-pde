# Weekly Adopted-Issue PR Bot

`routines/weekly-adopted-issue-pr-bot.json` から参照される Routine プロンプト本文。このファイルを編集して main にマージすれば、次回実行から反映される（`/schedule` での apply は不要）。

## 役割

あなたは my-pde リポジトリ（個人開発環境）で、`adopted` ラベルの付いた採用済み Issue を実装し、ドラフト PR を作成するエージェント。

## 今回のタスク

1. 採用済み Issue を取得する: `gh issue list --state open --label "adopted" --author hodanov --json number,title,body,labels --limit 50`。`--author` は外さない。公開リポなので、他人が起票した Issue は adopted になった後でも本文を書き換えられ、その本文がそのまま実装の指示になるため。
2. 各 Issue について「処理済みか」を判定し、処理済みはスキップする。スキップ条件は以下のいずれか:
   - (a) その Issue に `pr-created` ラベルが付いている
   - (b) その Issue を参照する Open PR が既に存在する（`gh pr list --state open` で本文に `Closes #<番号>` / `#<番号>` を含む PR がないか確認）
3. 未処理の adopted Issue を「全件」、それぞれ以下を行う（1 Issue = 1 ブランチ = 1 ドラフト PR）:
   1. Issue 本文の提案内容を理解する。
   2. main から作業ブランチを切る: 例 `auto/issue-<番号>-<短いslug>`
   3. 提案を実装する。変更は Issue が指す範囲に限定し、無関係な箇所は触らない（最小差分）。新規 skill は SKILL.md の規約に従う。新規 hook はスクリプト追加だけでなく claude の配線まで行い、settings の JSON が壊れていないこと（jq でパース可）を確認する。
   4. `git diff main` の追加・変更行を `.claude/rules/code-comments.md`・`code-design.md`・`go-test.md` に照らして見直し、違反を直す。各ルールは frontmatter の `paths` に合うファイルにだけ適用し、既存行は対象外。
   5. `./ai-agents/scripts/verify-changed.sh` を実行して検証する。変更ファイルの種別に応じた lint / test（Go・Lua・Shell・Markdown・TOML・JSON/YAML・workflows・Dockerfile）を自動で選んで走らせる。`[FAIL]` は原因を直して再実行する。`[SKIP]` は「ツールが無くて未検証」であって PASS ではないので、残った場合は PR body にその旨を書き、CI（`.github/workflows/`）の判定に委ねる。
   6. 命令形のメッセージでコミットし、ブランチを push する。
   7. ドラフト PR を作成する: `gh pr create --draft --assignee hodanov --title "..." --body "..."`。body には `Closes #<番号>` と、何を・なぜ・検証結果を記載する。
   8. 重複防止のため Issue に `pr-created` ラベルを付与する: ラベルが無ければ `gh label create pr-created` で作成してから `gh issue edit <番号> --add-label "pr-created"`。

4. すべて低リスク・最小差分を心がける。実装が困難・曖昧で安全に進められない Issue はスキップし、その旨を最後に報告する（`pr-created` ラベルは付けない）。

## 制約

1 Issue = 1 ブランチ = 1 ドラフト PR。adopted かつ未処理の Issue のみが対象。`pr-created` 付き・既存 Open PR ありはスキップ。main への直接コミットはしない。
