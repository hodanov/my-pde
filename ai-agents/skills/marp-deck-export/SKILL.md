---
name: marp-deck-export
description: >-
  5〜10 分のプレゼン資料を Marp（Markdown）で作成し、PDF / PPTX / HTML に書き出す。
  聞き手の問いと答え・用途を決める → 使う事実を出典付きで集める → 骨子（見出しの並びと各スライドの証拠）を
  ユーザーに承認してもらう → clean テーマの雛形で執筆し docs/slides/slug/YYYY-MM-DD_slug.md に保存 →
  文字量と画像の lint・初見の読み手テスト（cold read）・PNG での崩れ確認・目が行く所のテスト（glance test）→ 描画する。
  ADR や実装プランをスライドにまとめ直すときにも使う。
  「プレゼン資料を作りたい」「スライド」「発表資料」「Marp」「Google スライド用の pptx」
  などに言及されたときに使用する。
argument-hint: "[題材・伝えたいこと・聞き手 例: ADR-0012 を、Neovim プラグインを lazy-lock で固定する理由としてチームに 10 分で共有したい。投影用]"
metadata:
  version: 10
---

# /marp-deck-export スキル

## Goal

会話やリポジトリの実状況から、5〜10 分で話せるデッキを Marp Markdown で作り、PDF / PPTX / HTML に書き出す。
**正（source of truth）は `.md`**、描画物は生成物として扱う。

デッキの構造（誰の・どんな問いに・どの事実で答えるか）は人が決め、AI はそれを文と図にする。
そのため骨子をユーザーに承認してもらうまで本文を書かない。
承認後は、機械で測れるもの（文字量・画像の中の文字の大きさ）は lint で、
意味が伝わるかと目が行く所は文脈を持たない読み手で確かめる。

## Workflow

### 1. Brief: 聞き手の問いと答え・用途を決める

- 文脈はまず現在の会話から取り、足りない分だけリポジトリ・PR・`docs/`・実データで補う
- 題材が既存の ADR や `docs/plan/` なら、それを一次資料にする。文章を写さず、聞き手が判断する順に組み直す
  （ADR なら「何が問題か → 選択肢 → 選んだ理由 → 何が変わるか → 何をレビューしてほしいか」）
- 決めるもの:
  - **問い**: 聞き手がこの資料で知りたいことを、聞き手の言葉で 1 文に（例: AI に書かせた資料を、どうすれば読んでもらえるものにできるか）
  - **答え**: 問いへの答えを、平易な文で 1〜3 行。手段を縮めた格言にしない。章立てはこの答えから作る
  - **用途**: 投影用か配布用か（配布用は frontmatter に `class: handout`）、長さ
  - **ペルソナ**: 聞き手を 1〜3 行で。聞き手が知っている語・知らない語も書く（cold read にそのまま渡す）
- 冒頭の主張スライドには問いを置き、答えは章とまとめで示す。最後の主張スライドには、聞き手が明日からやることを書く
- 依頼から決まらないものも、ここでは質問しない。推奨案を仮置きし、Step 3 の骨子と一緒に確認する
  （質問はセッションで 1 回にまとめる）
- 枚数の目安は 1 スライド 20〜40 秒。5〜10 分なら本文 10〜14 枚（表紙・目次・扉・まとめは別）

### 2. Facts: 使う事実を出典付きで集める

デッキに載せる数値・固有名詞・挙動を 1 行ずつ並べ、出典と確認状態と、答えのどこを支えるかを付ける。

```text
F1 lazy-lock.json のプラグインは 42 個 — `jq 'length' nvim/lazy-lock.json` — 確認済み — 固定する対象の規模
F2 プラグイン更新で起動が壊れたのは過去 1 年で 3 回 — git log --grep=fix の目視 — 未確認（数え方が粗い） — 固定する理由
```

- 答えのどこも支えない事実は載せない。資料を作った経緯（何を数えた・何をやめた）は、聞き手が同じ判断をするときだけ載せる
- 出典は `file:line`、実行したコマンド、URL のどれか。数値はその場で数え直す（計画文書の古い値を写さない）
- 読んで確かめたものだけを「確認済み」にする。推測や記憶は「未確認」と書き、理由を添える
- このリストは別ファイルにしない。執筆時に、使ったスライドの発表者ノートへ `出典:` として移す

### 3. Outline: 骨子を出して承認を待つ

kebab-case のスラッグを決め、次をユーザーに出す。**承認されるまで本文を書かない。**

- 仮置きした問い・答え・用途・長さ・ペルソナ（Step 1 で決まらなかったもの）
- スライドごとに 1 行: 見出し / リード文（そのスライドで言いたいこと 1 文）/ 使う事実の番号 / 証拠の型と見てほしい所 1 か所（証拠を置くスライドだけ）
- 未確認の事実と、それを使うスライド

出す前に自分で確かめること:

- 見出しとリード文を順に読んで、Step 1 の答えに行き着くか
- 事実の番号が付かないリード文は、根拠の無い主張になっていないか（意見なら意見と分かる書き方にする）
- 章ごとの枚数が偏っていないか。章や項目を 3 つに揃えるために足していないか
- 見出しとリード文が `references/writing.md` の語の 6 項目と「AI っぽい言い回し」に当たらないか。型は `references/visual.md` の「証拠の型を選ぶ」から選ぶ

修正の指示があれば骨子を直して出し直す。

### 4. Draft: 承認された骨子どおりに書く

- `assets/marp-template.md`（clean テーマ / 16:9）をコピーして書く。骨子に無いスライドや節を足さない
- 文は `references/writing.md`、図・グラフ・スクショ・強調・レイアウトは `references/visual.md` に従う
- Step 2 の出典は、その事実を使ったスライドのノートに `出典:` で書く。未確認の事実は `未確認:` と書く
- 保存先は `docs/slides/<slug>/YYYY-MM-DD_<slug>.md`。画像は同じディレクトリの `assets/` に置き、`assets/<画像>` で参照する。
  同じ題材の別版（配布用・作り直し）は、同じディレクトリに日付や `-handout` を付けた名前で並べる

### 5. Check: 確かめて書き出す

1. **lint**: `scripts/lint_deck.sh <deck.md>` が通るまで直す。直し方は `references/visual.md` の「文字を減らす順序」と「スクショ」「図とグラフ」に従う。このステップでは PNG を見ない
2. **cold read**: `scripts/extract_visible_text.sh <deck.md>` の出力を、会話を引き継がない新しいサブエージェント
   （Claude Code なら `general-purpose`。fork は会話を引き継ぐので使わない）に `references/review.md` のプロンプトで読ませる。直したら lint を再実行する
3. **PNG で崩れを確認（1 回）**: `scripts/render_deck.sh <deck.md> png` の一覧画像（`sheet-*.png`）を見る。
   `references/visual.md` のチェックリストで気になるスライドだけ原寸を開く。直したスライドだけ再描画して見直す
4. **glance test**: 証拠を置いたスライドの PNG とぼかした PNG（`blur/`）を、新しいサブエージェントに `references/review.md` のプロンプトで見せる
5. **書き出し**: `scripts/render_deck.sh <deck.md> pdf,pptx` など。発表者ノートは PPTX のノートと HTML の発表者ビューに入る

### 6. Hand back: 人の判断が要るものを渡す

成果物のパスに加えて、次をユーザーに返す。無ければ「なし」と書く。

- 未確認のまま載せた事実と、そのスライド
- cold read・glance test の指摘のうち、直さなかったものと理由

## Notes

### 内容の原則

- ソースに無い主張・数値を足さない。事実と推測を混ぜない（推測は「〜と見ている」のように主体を書く）
- 1 スライド 1 メッセージ。見出しは話題か短い結論を 1 つだけ書く（「AI スロップとは何か」「レビューの手順」）。
  言いたいことは見出しに詰め込まず、本文冒頭の 1 文（リード文）に書く。見出しの幅の上限は lint が確かめる
- このスキルの中の言葉（見てほしい所、語の 6 項目、cold read、glance test、事実の番号 F1 など）をデッキの文に書かない。聞き手が知っている言葉に言い換える
- ユーザーの言語・トーンに合わせる

### Styling gotchas

- テーマは `clean`（`assets/themes/clean.css`）。色・余白・レイアウトはテーマで決まるので、デッキに `style:` を書かない。見た目を変えたいときはテーマを直す（全デッキに効く）
- テーマの `code {}` に背景色・文字色を付けたら、`pre` / `pre code` も別に指定する。さもないとインラインコード用の配色がブロックコードにも効いてコントラストが死ぬ
- Marp は一部の HTML タグをそのまま解釈する（`<b>` `<a>` `<span>` など）。本文に `<A>` のような英字の山括弧を書かない
- lint の幅は「全角 = 2、半角 = 1」の近似で、太字の英字は実際にはもっと広い。上限ぎりぎりの見出しは PNG で折り返しを確かめる

### Rendering

```bash
skills/marp-deck-export/scripts/lint_deck.sh <deck.md>
skills/marp-deck-export/scripts/extract_visible_text.sh <deck.md>
skills/marp-deck-export/scripts/render_deck.sh <deck.md> [formats]
```

- `formats` は既定 `pdf`。`pdf,pptx,html,png` のカンマ区切りで複数指定できる
- `png` は一時ディレクトリに出力し、そのパスを表示する。ImageMagick があれば、ぼかした PNG（`blur/`）と 9 枚ずつの一覧画像 `sheet-*.png` も作る
- `--pdf` と `--pptx` は 1 回の marp 実行で同時指定できないので、スクリプトは形式ごとに実行を分ける
- PDF / PPTX / PNG はヘッドレス Chromium を使う。`The browser is already running` や起動エラーで落ちるのは、サンドボックスが Chromium をブロックしているサイン。サンドボックス外で再実行する（`/sandbox` で調整可）。HTML は Chromium 不要。Chrome が無く Brave がある環境では Brave を使う（`CHROME_PATH` で上書き可）
- テーマはスクリプトが `--theme-set` で読み込む。VS Code の Marp 拡張でプレビューするなら、`markdown.marp.themes` にテーマのパスを足す
- lint は markdownlint-cli2（無ければ `npx`）で動き、Chromium は不要。デッキは標準入力で渡すので、リポジトリ側の markdownlint 設定の影響を受けない。画像はデッキのディレクトリからの相対パスで探し、PNG と SVG だけを測る
- Google スライドで使うなら、`pptx` を Google ドライブにアップし「Google スライドで開く」でインポートする

### Files

- `assets/marp-template.md` — 構成の見本（コピーして使う雛形）
- `assets/themes/clean.css` — テーマ（色・余白・レイアウト用クラス）
- `assets/charts/bar.svg` — 横棒グラフの雛形
- `references/writing.md` — 1 回で意味が取れる文の 8 項目、AI が書きがちな水増し、削ってよい語、書き換え例
- `references/visual.md` — 構成、証拠の型、見て分かるかの 5 項目、レイアウト用クラス、文字を減らす順序、PNG のチェックリスト
- `references/review.md` — cold read と glance test のプロンプトと結果の読み方
- `lint/slide-density.cjs` / `lint/slide-density.markdownlint-cli2.jsonc` — 文字量と画像の中の文字の大きさの lint とその上限（投影用 / 配布用）
- `lint/fixtures/` と `scripts/test_lint_deck.sh` — lint の回帰テスト（ルールや上限を変えたら実行する）
- `scripts/lint_deck.sh` / `scripts/extract_visible_text.sh` / `scripts/render_deck.sh` — lint、cold read 用の見える文字の抽出、描画
