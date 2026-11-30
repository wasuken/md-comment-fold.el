<!-- Section layout inspired by https://architecture.md/ -->
<!--
出典: ARCHITECTURE.md Template by timajwilliams (https://github.com/timajwilliams/architecture)。
archmd により節・見出し・説明を再構成し、ID マーカーと更新ルールを追加。
SPDX-License-Identifier: Apache-2.0
ライセンス全文: https://www.apache.org/licenses/LICENSE-2.0.txt
再配布時はこの表示を保持し、Apache-2.0 全文と archmd notices の出典表示を同梱する。
この表示はテンプレート・ルールに適用され、記載対象プロジェクトのライセンスは指定しない。
-->

# Architecture Overview

<!-- arch:project-structure | Project layout | Map the main directories to their responsibilities. -->

## Project layout

ソースはすべてルート直下にある。`md-comment-fold.el` がマイナーモード本体、`md-comment-fold-test.el` が ERT テスト、`README.md` が導入・設定・テスト手順、`LICENSE` が MIT ライセンスを収める。

<!-- arch:high-level-diagram | System map | Show the system overview and connections between major components. -->

## System map

Markdown バッファ → コード領域の検出 → コメントの正規表現検索・接頭辞フィルター → 対象候補の収集・グループ化 → overlay による折り畳み表示。編集フック → アイドルタイマー → 再走査、コマンド実行後のフック → カーソル位置のグループを展開する。

<!-- arch:core-components | Components | Describe each central module and the responsibility it owns. -->

## Components

- `md-comment-fold-mode`：バッファローカルのフックを登録し、無効化時にフック・タイマー・overlay を解除する。
- `md-comment-fold--code-ranges`：フェンスとインラインコードを独自走査し、有効な全 tree-sitter parser の検出範囲を併合する。tree-sitter のエラー時も独自走査は利用できるが、インデントコードの除外には parser が必要。
- `md-comment-fold--scan`：走査ごとにコード範囲を計算し、対象コメントの overlay を再生成する。対象の正規表現・接頭辞・除外設定は `defcustom` で変更する。
- `md-comment-fold--group-comments`：収集済みの対象候補を、間が空白・タブ・改行だけならまとめる。`md-comment-fold-merge-adjacent` が nil なら1コメントずつ扱う。
- `md-comment-fold--make-overlay` / `md-comment-fold--reveal`：単行・複数行の記号、ホバー表示、カーソル位置での原文表示を担う。バッファ本文や他モードのテキストプロパティは変更しない。
- `md-comment-fold--schedule`：編集後の再走査をバッファごとのアイドルタイマーで遅延する。

<!-- arch:data-stores | Data stores | Name persistent stores and their tables or collections without detailed schemas. -->
<!-- arch:external-integrations | External services | Identify outside services and the reason each connection exists. -->
<!-- arch:deployment-infrastructure | Build and deploy | Outline where the system runs and how changes reach it. -->
<!-- arch:decisions | Key decisions | Summarize each decision and its reason in one line. -->
<!-- arch:security-considerations | Security | Summarize access boundaries and protections for sensitive information. -->
<!-- arch:dev-testing-environment | Development and testing | Name essential development tools and checks and link to setup instructions. -->

## Development and testing

Emacs 29.1 以降で動作する。`md-comment-fold-test.el` は ERT で表示・解除・接頭辞フィルター・コード除外を検証し、tree-sitter の複数 parser とエラー時の動作はモックで確認する。[README.md](README.md) のバッチコマンドで実行する。

<!-- arch:future-considerations | Roadmap and known debt | Record likely architectural changes and unresolved design constraints. -->
<!-- arch:project-identification | About this project | Identify this project, its repository and maintainers, and its last reviewed date (YYYY-MM-DD). -->

## About this project

`md-comment-fold` は Markdown 内の HTML コメントを視覚的に畳む Emacs マイナーモード。作者は wasuken、リポジトリは [wasuken/md-comment-fold.el](https://github.com/wasuken/md-comment-fold.el)、ライセンスは MIT。最終確認日：2026-11-30。

<!-- arch:glossary | Glossary | Define local terminology that a new contributor needs to understand. -->
