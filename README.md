# md-comment-fold

Markdown バッファの HTML コメント(`<!-- ... -->`)を `§` に畳むマイナーモード。
ホバーで中身を表示、カーソルを乗せると元の文字が出て編集できる。

- バッファの文字は変えない(overlay のみ)。他のモードの表示プロパティと衝突しない
- フェンス付きコードブロックとインラインコード内のコメントは畳まない
- 複数行コメントは `§…` で表示

## 使い方

    (use-package md-comment-fold
      :ensure nil
      :load-path "~/src/md-comment-fold.el"
      :hook (markdown-ts-mode . md-comment-fold-mode))

## 畳まない場所

既定では、次の場所にある HTML コメントは畳まない。

- フェンス付きコードブロック(バッククォートまたはチルダが3個以上)
- インラインコード(同じ長さのバッククォート列で囲まれた範囲)

行頭のバッククォート列でも、同一行で閉じているコードスパンは
インラインコードとして扱う。フェンスが閉じていない場合は、バッファ末尾まで除外する。
インラインコードは改行をまたげるが、空行をまたがない。

tree-sitter の parser が動作している場合は、インデントコードブロックも除外する。
既知の制限として、tree-sitter が無い環境ではインデントコードブロックを判定しない。

## 連続するコメントのまとめ

畳む対象のコメント同士の間が空白・タブ・改行だけなら、1つにまとめて畳む。
間の空行も隠れ、改行を含む範囲は `md-comment-fold-multiline-glyph` で表示する。
前後の空行や空白は畳む範囲に含めない。ホバーすると各コメントの本文を改行区切りで表示し、
範囲内のコメントや間の空行にカーソルを置くと全体を展開する。

間に普通の文字や対象外のコメントがあれば、別々に畳む。
`md-comment-fold-merge-adjacent` を `nil` にすると、従来どおり1コメントずつ畳む。

## 設定

| 変数 | 既定値 | 意味 |
|---|---|---|
| `md-comment-fold-glyph` | `"§"` | 単行コメントの記号 |
| `md-comment-fold-multiline-glyph` | `"§…"` | 複数行コメントの記号 |
| `md-comment-fold-only-prefix` | `nil` | 設定すると、本文がこの接頭辞で始まるコメントだけ畳む(例: `"arch:"`) |
| `md-comment-fold-merge-adjacent` | `t` | 間が空白・タブ・改行だけの対象コメントをまとめて畳む |
| `md-comment-fold-skip-code-blocks` | `t` | フェンス付き・インデントコードブロック内を除外する(インデントは tree-sitter 使用時のみ) |
| `md-comment-fold-skip-inline-code` | `t` | インラインコード内を除外する |
| `md-comment-fold-regexp` | `<!--...-->` | 畳む対象の正規表現(group 1 が本文) |
| `md-comment-fold-idle-delay` | `0.1` | 編集後の再走査までの待ち秒 |

## テスト

    emacs -Q --batch -L . -l ert -l md-comment-fold-test.el -f ert-run-tests-batch-and-exit

## ライセンス

MIT
