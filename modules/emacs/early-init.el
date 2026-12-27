;;; early-init.el --- Early Emacs initialization. -*- lexical-binding: t; -*-

;; 起動を速くするため GC を止める (起動後は gcmh が閾値を戻す)。batch では止めない:
;; CI の全パッケージの新規導入は数分かかり、elpaca の待機ループが出すゴミが回収されず
;; 十数 GB まで膨らむ (閾値 64MiB なら 200MiB 弱で一定)。
(setq gc-cons-threshold (if noninteractive (* 64 1024 1024) most-positive-fixnum)
      gc-cons-percentage 0.6)
(setq read-process-output-max (* 1024 1024))

;; WSL では NixOS-WSL (wsl.interop.includePath の既定 true) が Windows 側の
;; PATH (/mnt/c/...、55 個ほど) を取り込む。`executable-find' はこれを 9p 越しに
;; 総当たりするため、1 回の検索が遅い。起動時は css-mode → browse-url が
;; ブラウザ 10 種ほどを、flycheck / fsharp-mode / sql-indent 等が各コマンドを
;; 探すので、起動が 0.95 秒から 3.5 秒に延びていた (2026-12-07 計測)。
;; Emacs から Windows の .exe を直接呼ぶ箇所は無いので、`exec-path' からだけ外す。
;; 環境変数 PATH は変えないので、子プロセス (wsl-open 等) からは引き続き呼べる。
;; 外すのは Windows のドライブ (/mnt/<1 文字>/) だけにする。WSL 以外のホストや
;; /mnt/wsl などで /mnt 配下を PATH に入れても影響しないように。
;; 文字列以外の要素 (nil はカレントディレクトリを表す) はそのまま残す。
(setq exec-path
      (let (dirs)
        (dolist (dir exec-path (nreverse dirs))
          (unless (and (stringp dir) (string-match-p "\\`/mnt/[a-z]/" dir))
            (push dir dirs)))))

;; see https://github.com/jschaf/esup/issues/54#issue-317095645
(add-hook 'emacs-startup-hook
          (lambda ()
            (message "Emacs ready in %s with %d garbage collections."
                     (format "%.2f seconds"
                             (float-time
                              (time-subtract after-init-time before-init-time)))
                     gcs-done)))

(setopt load-prefer-newer t)
;; NOTE: newcomers-presets 由来の frame-inhibit-implied-resize t は入れない。
;; init.el:139-147 で起動後に set-face-attribute でデフォルトフォントを
;; UDEV Gothic JPDOC に差し替えているため、暗黙リサイズを止めるとフレームの
;; ピクセルサイズが固定されたまま文字セルだけ大きくなり、行数・桁数が減る
;; (ウィンドウが縮み、幅不足でスプラッシュの GNU ロゴも出なくなる)。
;; 既定の '(tab-bar-lines) のままにしておくこと。
(push '(tool-bar-lines . 0) default-frame-alist)

;; doom-solarized-light のフラッシュ防止
(push '(background-color . "#FDF6E3") default-frame-alist)
(push '(foreground-color . "#657B83") default-frame-alist)

;; elpaca takes over package management
(setq package-enable-at-startup nil)

(with-eval-after-load 'comp
  (setopt native-comp-async-jobs-number (num-processors))
  ;; 既定値の 2 のままにする (3 にしない)。speed 3 はネイティブコンパイラに
  ;; 「同じコンパイル単位 (同一ファイル) で定義された関数は再定義されない」と
  ;; 仮定させ、その呼び出しを直接呼び出しに最適化する。結果として
  ;; `advice-add' と関数の再定義が素通りされる。
  ;; 実害があった例: Mew の master password を 1Password から供給する
  ;; `mew-read-passwd' の advice が、同じ mew-passwd.el 内の
  ;; `mew-passwd-read-passwd' から直接呼ばれるため無視され、毎回手入力を
  ;; 求められていた (docs/mew.md「native-comp-speed と advice」)。
  ;; init.el の advice はいずれも他人のパッケージの内部関数に当てているので、
  ;; この最適化とは両立しない。
  (setq native-comp-speed 2))

(provide 'early-init)
