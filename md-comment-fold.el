;;; md-comment-fold.el --- Fold HTML comments in Markdown buffers  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 wasuken

;; Author: wasuken
;; Version: 0.1.0
;; Package-Requires: ((emacs "29.1"))
;; Keywords: outlines, convenience, text
;; URL: https://github.com/wasuken/md-comment-fold.el

;; This file is not part of GNU Emacs.

;; Released under the MIT License.  See the LICENSE file.

;;; Commentary:

;; `md-comment-fold-mode' is a minor mode that visually folds HTML
;; comments (<!-- ... -->) in Markdown buffers into a small glyph.
;; Hovering over the glyph shows the comment text.  Moving point onto
;; the comment shows the original text so that it can be edited.
;;
;; Comments are folded with overlays only; the buffer text is never
;; changed, and text properties set by other modes are left alone.
;;
;; Usage:
;;
;;   (add-hook 'markdown-ts-mode-hook #'md-comment-fold-mode)
;;
;; To fold only comments whose body starts with a given prefix:
;;
;;   (setq md-comment-fold-only-prefix "arch:")

;;; Code:

(defvar md-comment-fold-mode)
(declare-function treesit-node-type "treesit")
(declare-function treesit-parser-list "treesit")
(declare-function treesit-parser-root-node "treesit")
(declare-function treesit-node-child-count "treesit")
(declare-function treesit-node-child "treesit")
(declare-function treesit-node-start "treesit")
(declare-function treesit-node-end "treesit")

(defgroup md-comment-fold nil
  "Fold HTML comments in Markdown buffers."
  :group 'text
  :prefix "md-comment-fold-")

(defcustom md-comment-fold-glyph "§"
  "Glyph shown in place of a single-line comment."
  :type 'string)

(defcustom md-comment-fold-multiline-glyph "§…"
  "Glyph shown in place of a multi-line comment."
  :type 'string)

(defcustom md-comment-fold-regexp "<!--\\(\\(?:.\\|\n\\)*?\\)-->"
  "Regexp matching a comment to fold.
Group 1 should match the comment body.  If the regexp has no group 1,
the whole match is used as the body."
  :type 'regexp)

(defcustom md-comment-fold-only-prefix nil
  "If non-nil, fold only comments whose trimmed body starts with this string."
  :type '(choice (const :tag "Fold all comments" nil)
                 (string :tag "Prefix")))

(defcustom md-comment-fold-merge-adjacent t
  "非 nil なら、間が空白・タブ・改行だけの対象コメントをまとめて畳む。"
  :type 'boolean)

(defcustom md-comment-fold-skip-code-blocks t
  "If non-nil, do not fold comments inside fenced or indented code blocks.
Indented code blocks require an active tree-sitter parser."
  :type 'boolean)

(defcustom md-comment-fold-skip-inline-code t
  "If non-nil, do not fold comments inside inline backtick code spans."
  :type 'boolean)

(defcustom md-comment-fold-idle-delay 0.1
  "Seconds of idle time before re-scanning after an edit."
  :type 'number)

(defvar-local md-comment-fold--timer nil)

(defun md-comment-fold--fence-ranges ()
  "Return sorted, half-open ranges of fenced code blocks."
  (save-excursion
    (goto-char (point-min))
    (let (ranges start character size)
      (while (not (eobp))
        (when (looking-at " \\{0,3\\}\\(`\\{3,\\}\\|~\\{3,\\}\\)\\(.*\\)$")
          (let* ((run (match-string 1))
                 (tail (match-string 2))
                 (char (aref run 0)))
            (if start
                (when (and (= char character)
                           (>= (length run) size)
                           (string-match-p "\\`[ \t]*\\'" tail))
                  (push (cons start (min (point-max) (1+ (line-end-position))))
                        ranges)
                  (setq start nil))
              (when (or (= char ?~) (not (string-search "`" tail)))
                (setq start (point) character char size (length run))))))
        (forward-line 1))
      (when start
        (push (cons start (point-max)) ranges))
      (nreverse ranges))))

(defun md-comment-fold--span-ranges (tokens)
  "Pair backtick TOKENS within one paragraph and return code ranges.
TOKENS are vectors [START END ESCAPED NEXT], in reverse buffer order.
Only equal-length runs can pair; escaped runs cannot open a span."
  (let ((next (make-hash-table :test #'eql)) ranges)
    (dolist (token tokens)
      (let ((size (- (aref token 1) (aref token 0))))
        (aset token 3 (gethash size next))
        (puthash size token next)))
    (setq tokens (nreverse tokens))
    (while tokens
      (let* ((token (pop tokens))
             (close (aref token 3)))
        (when (and close (not (aref token 2)))
          (push (cons (aref token 0) (aref close 1)) ranges)
          (while (and tokens (<= (aref (car tokens) 0) (aref close 0)))
            (pop tokens)))))
    ranges))

(defun md-comment-fold--inline-ranges (start end)
  "Return inline code ranges between START and END, outside fences."
  (save-excursion
    (goto-char start)
    (let (tokens ranges)
      (while (re-search-forward "`+\\|\n[ \t]*\n" end t)
        (if (= (char-after (match-beginning 0)) ?`)
            (let ((beg (match-beginning 0))
                  (finish (match-end 0))
                  (slashes 0))
              (save-excursion
                (goto-char beg)
                (while (and (> (point) start) (= (char-before) ?\\))
                  (setq slashes (1+ slashes))
                  (backward-char)))
              (push (vector beg finish (= (% slashes 2) 1) nil) tokens))
          (setq ranges (nconc (md-comment-fold--span-ranges tokens) ranges)
                tokens nil)))
      (nconc (md-comment-fold--span-ranges tokens) ranges))))

(defun md-comment-fold--treesit-ranges ()
  "Collect enabled code ranges from all active tree-sitter parsers.
Walking each parser root also covers the separate markdown-inline parser.
On any tree-sitter error, leave range detection to the fallback scanner."
  (condition-case nil
      (when (and (fboundp 'treesit-parser-list) (treesit-parser-list))
        (let (ranges)
          (dolist (parser (treesit-parser-list))
            (let ((nodes (list (treesit-parser-root-node parser))))
              (while nodes
                (let* ((node (pop nodes))
                       (type (treesit-node-type node)))
                  (if (or (and md-comment-fold-skip-code-blocks
                               (member type '("fenced_code_block"
                                              "indented_code_block")))
                          (and md-comment-fold-skip-inline-code
                               (equal type "code_span")))
                      (push (cons (treesit-node-start node)
                                  (treesit-node-end node)) ranges)
                    (dotimes (i (treesit-node-child-count node))
                      (push (treesit-node-child node i) nodes)))))))
          ranges))
    (error nil)))

(defun md-comment-fold--code-ranges ()
  "Compute sorted code ranges once for the current scan.
Always find fences first so their backticks cannot open inline spans."
  (when (or md-comment-fold-skip-code-blocks md-comment-fold-skip-inline-code)
    (let* ((fences (md-comment-fold--fence-ranges))
           (ranges (and md-comment-fold-skip-code-blocks (copy-sequence fences)))
           (start (point-min)))
      (when md-comment-fold-skip-inline-code
        (dolist (fence fences)
          (setq ranges (nconc (md-comment-fold--inline-ranges start (car fence))
                              ranges)
                start (cdr fence)))
        (setq ranges (nconc (md-comment-fold--inline-ranges start (point-max))
                            ranges)))
      (sort (nconc (md-comment-fold--treesit-ranges) ranges)
            (lambda (a b) (< (car a) (car b)))))))

(defun md-comment-fold--clear ()
  "Delete all fold overlays in the current buffer."
  (remove-overlays (point-min) (point-max) 'md-comment-fold t))

(defun md-comment-fold--make-overlay (start end body)
  "START から END を畳み、BODY をホバー表示する。"
  (let* ((glyph (if (save-excursion
                     (goto-char start)
                     (search-forward "\n" end t))
                    md-comment-fold-multiline-glyph
                  md-comment-fold-glyph))
         (str (propertize glyph 'face 'shadow))
         (ov (make-overlay start end nil t nil)))
    (overlay-put ov 'md-comment-fold t)
    (overlay-put ov 'md-comment-fold-str str)
    (overlay-put ov 'priority 100)
    (overlay-put ov 'evaporate t)
    (overlay-put ov 'display str)
    (overlay-put ov 'help-echo body)
    ov))

(defun md-comment-fold--group-comments (comments)
  "出現順の COMMENTS を、間が空白・タブ・改行だけのグループに分ける。
各候補は (開始位置 終了位置 本文)。まとめる設定が nil なら個別に返す。"
  (let (groups group previous)
    (dolist (comment comments)
      (if (and md-comment-fold-merge-adjacent previous
               (save-excursion
                 (goto-char (cadr previous))
                 (skip-chars-forward " \t\n" (car comment))
                 (= (point) (car comment))))
          (push comment group)
        (when group
          (push (nreverse group) groups))
        (setq group (list comment)))
      (setq previous comment))
    (when group
      (push (nreverse group) groups))
    (nreverse groups)))

(defun md-comment-fold--reveal ()
  "Show the original text of the comment at point; fold the others."
  (let ((pt (point)))
    (dolist (ov (overlays-in (point-min) (point-max)))
      (when (overlay-get ov 'md-comment-fold)
        (overlay-put ov 'display
                     (if (and (>= pt (overlay-start ov))
                              (<= pt (overlay-end ov)))
                         nil
                       (overlay-get ov 'md-comment-fold-str)))))))

(defun md-comment-fold--scan ()
  "Re-scan the whole buffer and fold matching comments."
  (when md-comment-fold-mode
    (save-excursion
      (save-match-data
        (md-comment-fold--clear)
        (let ((ranges (md-comment-fold--code-ranges)) comments)
          (goto-char (point-min))
          (while (re-search-forward md-comment-fold-regexp nil t)
            (let* ((start (match-beginning 0))
                   (end (match-end 0))
                   (body (string-trim (or (match-string 1) (match-string 0)))))
              (while (and ranges (<= (cdar ranges) start))
                (pop ranges))
              (if (and ranges (<= (caar ranges) start))
                  (goto-char (1+ start))
                (when (or (null md-comment-fold-only-prefix)
                          (string-prefix-p md-comment-fold-only-prefix body))
                  (push (list start end body) comments)))))
          (dolist (group (md-comment-fold--group-comments (nreverse comments)))
            (md-comment-fold--make-overlay
             (caar group) (cadr (car (last group)))
             (mapconcat #'caddr group "\n"))))))
    (md-comment-fold--reveal)))

(defun md-comment-fold--schedule (&rest _)
  "Schedule a re-scan after an edit."
  (when (timerp md-comment-fold--timer)
    (cancel-timer md-comment-fold--timer))
  (let ((buf (current-buffer)))
    (setq md-comment-fold--timer
          (run-with-idle-timer
           md-comment-fold-idle-delay nil
           (lambda ()
             (when (buffer-live-p buf)
               (with-current-buffer buf
                 (md-comment-fold--scan))))))))

;;;###autoload
(define-minor-mode md-comment-fold-mode
  "Fold HTML comments in the current buffer into a small glyph.
Hover over the glyph to see the comment; move point onto it to edit."
  :lighter " Fold"
  (if md-comment-fold-mode
      (progn
        (add-hook 'after-change-functions #'md-comment-fold--schedule nil t)
        (add-hook 'post-command-hook #'md-comment-fold--reveal nil t)
        (md-comment-fold--scan))
    (remove-hook 'after-change-functions #'md-comment-fold--schedule t)
    (remove-hook 'post-command-hook #'md-comment-fold--reveal t)
    (when (timerp md-comment-fold--timer)
      (cancel-timer md-comment-fold--timer))
    (md-comment-fold--clear)))

(provide 'md-comment-fold)

;;; md-comment-fold.el ends here
