;;; md-comment-fold-test.el --- Tests for md-comment-fold  -*- lexical-binding: t; -*-

(require 'ert)
(require 'seq)
(require 'cl-lib)
;; 古いコンパイル済みファイルがあっても、更新したソースを検証する。
(let ((load-prefer-newer t))
  (require 'md-comment-fold))

(defmacro md-comment-fold-test--with (text &rest body)
  (declare (indent 1))
  `(with-temp-buffer
     (insert ,text)
     (goto-char (point-min))
     ,@body))

(defun md-comment-fold-test--ovs ()
  (seq-filter (lambda (o) (overlay-get o 'md-comment-fold))
              (overlays-in (point-min) (point-max))))

(ert-deftest md-comment-fold-single-line ()
  (md-comment-fold-test--with "a\n<!-- x -->\nb\n"
			      (md-comment-fold-mode 1)
			      (let ((ovs (md-comment-fold-test--ovs)))
				(should (= 1 (length ovs)))
				(should (equal "§" (substring-no-properties
						    (overlay-get (car ovs) 'display)))))))

(ert-deftest md-comment-fold-consecutive-lines ()
  (md-comment-fold-test--with "a\n<!-- x -->\n<!-- y -->\n<!-- z -->\nb\n"
			      (md-comment-fold-mode 1)
			      (should (= 1 (length (md-comment-fold-test--ovs))))))

(ert-deftest md-comment-fold-group-ranges-and-bodies ()
  (dolist (case '(("<!-- a -->\n\n  \n<!-- b -->\n" "a\nb")
                  ("<!-- a -->\t<!-- b -->\n" "a\nb")
                  ("<!-- a --><!-- b -->\n" "a\nb")
                  ("x\n\n<!-- a -->\n\n<!-- b -->\n\ny\n" "a\nb")
                  ("<!-- a -->\n<!-- b -->\n<!-- c -->\n" "a\nb\nc")
                  ("<!-- a -->\n" "a")
                  ("<!-- \n a \n -->\n" "a")))
    (ert-info ((car case))
      (md-comment-fold-test--with (car case)
				  (let ((md-comment-fold-glyph "単行")
					(md-comment-fold-multiline-glyph "複数行")
					(start (progn (search-forward "<!--") (match-beginning 0)))
					(end (progn
					       (while (search-forward "-->" nil t))
					       (point))))
				    (md-comment-fold-mode 1)
				    (let* ((ovs (md-comment-fold-test--ovs))
					   (ov (car ovs)))
				      (should (= 1 (length ovs)))
				      (should (= start (overlay-start ov)))
				      (should (= end (overlay-end ov)))
				      (should (equal (cadr case) (overlay-get ov 'help-echo)))
				      (should (equal (if (string-search "\n" (buffer-substring start end))
							 "複数行" "単行")
						     (substring-no-properties
						      (overlay-get ov 'md-comment-fold-str))))
				      (should (= 100 (overlay-get ov 'priority)))
				      (should (overlay-get ov 'evaporate))))))))

(ert-deftest md-comment-fold-group-separators ()
  (dolist (separator '("\ntext\n" "\r" "\n<!-- other -->\n"))
    (md-comment-fold-test--with
     (concat "<!-- arch:a -->" separator "<!-- arch:b -->\n")
     (let ((md-comment-fold-only-prefix "arch:"))
       (md-comment-fold-mode 1)
       (let ((ovs (sort (md-comment-fold-test--ovs)
                        (lambda (a b) (< (overlay-start a) (overlay-start b))))))
         (should (= 2 (length ovs)))
         (dolist (ov ovs)
           (should (equal "<!-- " (buffer-substring
                                   (overlay-start ov) (+ 5 (overlay-start ov)))))
           (should (= (overlay-end ov) (+ 15 (overlay-start ov)))))
         (should (equal '("arch:a" "arch:b")
                        (mapcar (lambda (ov) (overlay-get ov 'help-echo)) ovs))))))))

(ert-deftest md-comment-fold-group-reveal ()
  (md-comment-fold-test--with "x\n<!-- a -->\n\n<!-- b -->\n\n<!-- c -->\ny\n"
			      (md-comment-fold-mode 1)
			      (let ((ov (car (md-comment-fold-test--ovs))))
				(should (= 1 (length (md-comment-fold-test--ovs))))
				;; 各コメントと間の空行を含む、範囲内の全位置で展開する。
				(cl-loop for pos from (overlay-start ov) below (overlay-end ov)
					 do (goto-char pos)
					 (md-comment-fold--reveal)
					 (should-not (overlay-get ov 'display)))
				(dolist (pos (list (point-min) (point-max)))
				  (goto-char pos)
				  (md-comment-fold--reveal)
				  (should (equal (overlay-get ov 'md-comment-fold-str)
						 (overlay-get ov 'display)))))))

(ert-deftest md-comment-fold-merge-disabled ()
  (md-comment-fold-test--with "<!-- a -->\n<!-- b -->\n<!-- c -->\n"
			      (let ((md-comment-fold-merge-adjacent nil))
				(md-comment-fold-mode 1)
				(let ((ovs (sort (md-comment-fold-test--ovs)
						 (lambda (a b) (< (overlay-start a) (overlay-start b))))))
				  (should (= 3 (length ovs)))
				  (should (equal '("a" "b" "c")
						 (mapcar (lambda (ov) (overlay-get ov 'help-echo)) ovs)))
				  (dolist (ov ovs)
				    (should (= 10 (- (overlay-end ov) (overlay-start ov))))
				    (should (equal md-comment-fold-glyph
						   (substring-no-properties
						    (overlay-get ov 'md-comment-fold-str)))))))))

(ert-deftest md-comment-fold-multiline ()
  (md-comment-fold-test--with "a\n<!-- x\ny -->\nb\n"
			      (md-comment-fold-mode 1)
			      (let ((ovs (md-comment-fold-test--ovs)))
				(should (= 1 (length ovs)))
				(should (equal "§…" (substring-no-properties
						     (overlay-get (car ovs) 'display)))))))

(ert-deftest md-comment-fold-skips-fenced-code ()
  (md-comment-fold-test--with "a\n```\n<!-- x -->\n```\n<!-- y -->\n"
			      (md-comment-fold-mode 1)
			      (should (= 1 (length (md-comment-fold-test--ovs))))))

(ert-deftest md-comment-fold-prefix-filter ()
  (md-comment-fold-test--with "a\n<!-- arch:x -->\n<!-- other -->\n"
			      (let ((md-comment-fold-only-prefix "arch:"))
				(md-comment-fold-mode 1)
				(should (= 1 (length (md-comment-fold-test--ovs)))))))

(ert-deftest md-comment-fold-reveal-at-point ()
  (md-comment-fold-test--with "a\n<!-- x -->\nb\n"
			      (md-comment-fold-mode 1)
			      (goto-char (+ (point-min) 4))
			      (md-comment-fold--reveal)
			      (should (null (overlay-get (car (md-comment-fold-test--ovs)) 'display)))))

(ert-deftest md-comment-fold-disable-clears ()
  (md-comment-fold-test--with "a\n<!-- x -->\nb\n"
			      (md-comment-fold-mode 1)
			      (md-comment-fold-mode -1)
			      (should (null (md-comment-fold-test--ovs)))))

(ert-deftest md-comment-fold-code-exclusions ()
  ;; Each case runs in a plain buffer, without tree-sitter parsers.
  (dolist (case '(("a `<!-- x -->` b\n<!-- y -->\n" 1)
                  ("a ``<!-- x -->`` b\n<!-- y -->\n" 1)
                  ("```<!-- x -->```\n<!-- y -->\n" 1)
                  ("`<!--` x\n<!-- y -->\n" 1)
                  ("````\n```\n<!-- x -->\n```\n````\n<!-- y -->\n" 1)
                  ("~~~\n<!-- x -->\n~~~\n<!-- y -->\n" 1)
                  ("```\n<!-- x -->\n" 0)
                  ("<!-- use `x` here -->\n" 1)
                  ("a \\`<!-- x -->\n" 1)
                  ;; Equal-length runs, paragraph boundaries and escaping.
                  ("``a`<!-- x -->b``\n<!-- y -->\n" 1)
                  ("`<!-- x -->\n\n`\n" 1)
                  ("`<!-- x -->\n \t\n`\n" 1)
                  ("`a\n<!-- x -->`\n<!-- y -->\n" 1)
                  ("``<!-- x -->`\n" 1)
                  ("\\\\`<!-- x -->`\n<!-- y -->\n" 1)
                  ;; Fence indentation, matching characters and closing tails.
                  ("   ``` md\n<!-- x -->\n   ```` \t\n<!-- y -->\n" 1)
                  ("    ```\n<!-- x -->\n" 1)
                  ("\t```\n<!-- x -->\n" 1)
                  ("```\n~~~\n<!-- x -->\n```\n<!-- y -->\n" 1)
                  ("~~~\n```\n<!-- x -->\n~~~\n<!-- y -->\n" 1)
                  ("```\n``` trailing\n<!-- x -->\n```\n<!-- y -->\n" 1)
                  ("    <!-- x -->\n" 1)
                  ;; The first closing delimiter still terminates a comment.
                  ("<!-- use `-->` here -->\n" 1)))
    (ert-info ((car case))
      (md-comment-fold-test--with (car case)
				  (md-comment-fold-mode 1)
				  (should (= (cadr case) (length (md-comment-fold-test--ovs))))
				  (when (string-search "<!-- y -->" (car case))
				    (should (equal "y" (overlay-get (car (md-comment-fold-test--ovs))
								    'help-echo))))))))

(ert-deftest md-comment-fold-inline-option ()
  (md-comment-fold-test--with "a `<!-- x -->` b\n<!-- y -->\n"
			      (let ((md-comment-fold-skip-inline-code nil))
				(md-comment-fold-mode 1)
				(should (= 2 (length (md-comment-fold-test--ovs)))))))

(ert-deftest md-comment-fold-block-option ()
  (md-comment-fold-test--with "```\n<!-- x -->\n```\n`<!-- y -->`\n"
			      (let ((md-comment-fold-skip-code-blocks nil))
				(md-comment-fold-mode 1)
				(let ((ovs (md-comment-fold-test--ovs)))
				  (should (= 1 (length ovs)))
				  (should (equal "x" (overlay-get (car ovs) 'help-echo)))))))

(ert-deftest md-comment-fold-no-code-exclusions ()
  (md-comment-fold-test--with "```\n<!-- x -->\n```\n`<!-- y -->`\n"
			      (let ((md-comment-fold-skip-code-blocks nil)
				    (md-comment-fold-skip-inline-code nil))
				(md-comment-fold-mode 1)
				(should (= 2 (length (md-comment-fold-test--ovs)))))))

(ert-deftest md-comment-fold-code-ranges-once-per-scan ()
  (let ((original (symbol-function 'md-comment-fold--code-ranges))
        (calls 0))
    (cl-letf (((symbol-function 'md-comment-fold--code-ranges)
               (lambda ()
                 (setq calls (1+ calls))
                 (funcall original))))
      (md-comment-fold-test--with "`<!--` x\n<!-- y -->\n<!-- z -->\n"
				  (md-comment-fold-mode 1)
				  (should (= 1 calls))
				  (should (= 1 (length (md-comment-fold-test--ovs))))
				  (md-comment-fold--scan)
				  (should (= 2 calls))
				  (should (= 1 (length (md-comment-fold-test--ovs))))))))

(ert-deftest md-comment-fold-treesit-error-falls-back ()
  (cl-letf (((symbol-function 'treesit-parser-list) (lambda () '(parser)))
            ((symbol-function 'treesit-parser-root-node)
             (lambda (_) (error "Parser unavailable"))))
    (md-comment-fold-test--with "`<!-- x -->`\n~~~\n<!-- z -->\n~~~\n<!-- y -->\n"
				(md-comment-fold-mode 1)
				(should (= 1 (length (md-comment-fold-test--ovs)))))))

(ert-deftest md-comment-fold-treesit-all-parsers ()
  ;; Mock separate block and inline parsers, including HTML nodes that must
  ;; remain foldable.  These tests also work on Emacs without grammars.
  (cl-letf (((symbol-function 'treesit-parser-list)
             (lambda () '(block inline)))
            ((symbol-function 'treesit-parser-root-node)
             (lambda (parser)
               (if (eq parser 'block)
                   '("document" 1 34 ("indented_code_block" 1 15)
                     ("html_block" 27 34))
                 '("inline" 1 34 ("code_span" 15 27)
                   ("html_tag" 27 34)))))
            ((symbol-function 'treesit-node-type) #'car)
            ((symbol-function 'treesit-node-start) #'cadr)
            ((symbol-function 'treesit-node-end) #'caddr)
            ((symbol-function 'treesit-node-child-count)
             (lambda (node) (length (cdddr node))))
            ((symbol-function 'treesit-node-child)
             (lambda (node index) (nth index (cdddr node)))))
    (md-comment-fold-test--with "    <!-- x -->\n<!-- y -->\n<!-- z -->\n"
				(md-comment-fold-mode 1)
				(let ((ovs (md-comment-fold-test--ovs)))
				  (should (= 1 (length ovs)))
				  (should (equal "z" (overlay-get (car ovs) 'help-echo)))))))

(provide 'md-comment-fold-test)

;;; md-comment-fold-test.el ends here
