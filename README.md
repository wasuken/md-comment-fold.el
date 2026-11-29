# md-comment-fold

Markdown バッファの HTML コメント(`<!-- ... -->`)を `§` に畳むマイナーモード。
ホバーで中身を表示、カーソルを乗せると元の文字が出て編集できる。

- バッファの文字は変えない(overlay のみ)。他のモードの表示プロパティと衝突しない
- コードブロック内の `<!--` は畳まない(tree-sitter があればそれを使う)
- 複数行コメントは `§…` で表示

## 使い方

    (use-package md-comment-fold
      :ensure nil
      :load-path "~/src/md-comment-fold"
      :hook (markdown-ts-mode . md-comment-fold-mode))

## 設定

| 変数 | 既定値 | 意味 |
|---|---|---|
| `md-comment-fold-glyph` | `"§"` | 単行コメントの記号 |
| `md-comment-fold-multiline-glyph` | `"§…"` | 複数行コメントの記号 |
| `md-comment-fold-only-prefix` | `nil` | 設定すると、本文がこの接頭辞で始まるコメントだけ畳む(例: `"arch:"`) |
| `md-comment-fold-skip-code-blocks` | `t` | コードブロック内を除外する |
| `md-comment-fold-regexp` | `<!--...-->` | 畳む対象の正規表現(group 1 が本文) |
| `md-comment-fold-idle-delay` | `0.1` | 編集後の再走査までの待ち秒 |

## テスト

    emacs -Q --batch -L . -l ert -l md-comment-fold-test.el -f ert-run-tests-batch-and-exit

## ライセンス

MIT
