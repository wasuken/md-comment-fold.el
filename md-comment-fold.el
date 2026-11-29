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
(declare-function treesit-node-at "treesit")
(declare-function treesit-parent-until "treesit")
(declare-function treesit-node-type "treesit")
(declare-function treesit-parser-list "treesit")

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

(defcustom md-comment-fold-skip-code-blocks t
  "If non-nil, do not fold comments inside code blocks."
  :type 'boolean)

(defcustom md-comment-fold-idle-delay 0.1
  "Seconds of idle time before re-scanning after an edit."
  :type 'number)

(defvar-local md-comment-fold--timer nil)

(defun md-comment-fold--in-fence-p (pos)
  "Return non-nil if POS is inside a fenced code block (fence-count heuristic)."
  (save-excursion
    (save-match-data
      (goto-char (point-min))
      (let ((n 0))
        (while (re-search-forward "^[ \t]*\\(?:```\\|~~~\\)" pos t)
          (setq n (1+ n)))
        (= 1 (% n 2))))))

(defun md-comment-fold--in-code-p (pos)
  "Return non-nil if POS is inside a code block.
Use tree-sitter when a parser is active, otherwise count fences."
  (condition-case nil
      (if (and (fboundp 'treesit-parser-list) (treesit-parser-list))
          (let ((node (treesit-node-at pos)))
            (and node
                 (treesit-parent-until
                  node
                  (lambda (n)
                    (member (treesit-node-type n)
                            '("fenced_code_block" "indented_code_block")))
                  t)
                 t))
        (md-comment-fold--in-fence-p pos))
    (error nil)))

(defun md-comment-fold--clear ()
  "Delete all fold overlays in the current buffer."
  (remove-overlays (point-min) (point-max) 'md-comment-fold t))

(defun md-comment-fold--make-overlay (start end body)
  "Make a fold overlay from START to END for comment BODY."
  (let* ((glyph (if (string-search "\n" body)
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
        (goto-char (point-min))
        (while (re-search-forward md-comment-fold-regexp nil t)
          (let* ((start (match-beginning 0))
                 (end (match-end 0))
                 (body (string-trim (or (match-string 1) (match-string 0)))))
            (when (and (or (null md-comment-fold-only-prefix)
                           (string-prefix-p md-comment-fold-only-prefix body))
                       (not (and md-comment-fold-skip-code-blocks
                                 (md-comment-fold--in-code-p start))))
              (md-comment-fold--make-overlay start end body))))))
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
