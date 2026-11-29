;;; md-comment-fold-test.el --- Tests for md-comment-fold  -*- lexical-binding: t; -*-

(require 'ert)
(require 'seq)
(require 'md-comment-fold)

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
    (should (= 3 (length (md-comment-fold-test--ovs))))))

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

(provide 'md-comment-fold-test)

;;; md-comment-fold-test.el ends here
