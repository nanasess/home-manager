;;; init.el --- Emacs initialization file.

;; Author: Kentaro Ohkouchi  <nanasess@fsm.ne.jp>
;; URL: git://github.com/nanasess/dot.emacs.git

;;; Code:
;; see https://github.com/syl20bnr/spacemacs/commit/72c89df995ee1e4eb32ab982deb0911093048f20
(defconst my/saved-file-name-handler-alist file-name-handler-alist)
(setq file-name-handler-alist nil)

(when load-file-name
  (setq user-emacs-directory (file-name-directory load-file-name)))

(defvar external-directory (expand-file-name "~/OneDrive - Skirnir Inc/emacs/"))
(setopt debug-on-error t)
(setopt warning-minimum-level :error)

;;;; ============================================================
;;;; elpaca bootstrap
;;;; ============================================================
(defvar elpaca-installer-version 0.12)
(defvar elpaca-directory (expand-file-name "elpaca/" user-emacs-directory))
(defvar elpaca-builds-directory (expand-file-name "builds/" elpaca-directory))
(defvar elpaca-sources-directory (expand-file-name "sources/" elpaca-directory))
(defvar elpaca-order '(elpaca :repo "https://github.com/progfolio/elpaca.git"
                              :ref nil :depth 1 :inherit ignore
                              :files (:defaults "elpaca-test.el" (:exclude "extensions"))
                              :build (:not elpaca-activate)))
(let* ((repo  (expand-file-name "elpaca/" elpaca-sources-directory))
       (build (expand-file-name "elpaca/" elpaca-builds-directory))
       (order (cdr elpaca-order))
       (default-directory repo))
  (add-to-list 'load-path (if (file-exists-p build) build repo))
  (unless (file-exists-p repo)
    (make-directory repo t)
    (condition-case-unless-debug err
        (if-let* ((buffer (pop-to-buffer-same-window "*elpaca-bootstrap*"))
                  ((zerop (apply #'call-process `("git" nil ,buffer t "clone"
                                                  ,@(when-let* ((depth (plist-get order :depth)))
                                                      (list (format "--depth=%d" depth) "--no-single-branch"))
                                                  ,(plist-get order :repo) ,repo))))
                  ((zerop (call-process "git" nil buffer t "checkout"
                                        (or (plist-get order :ref) "--"))))
                  (emacs (concat invocation-directory invocation-name))
                  ((zerop (call-process emacs nil buffer nil "-Q" "-L" "." "--batch"
                                        "--eval" "(byte-recompile-directory \".\" 0 'force)")))
                  ((require 'elpaca))
                  ((elpaca-generate-autoloads "elpaca" repo)))
            (progn (message "%s" (buffer-string)) (kill-buffer buffer))
          (error "%s" (with-current-buffer buffer (buffer-string))))
      ((error) (warn "%s" err) (delete-directory repo 'recursive))))
  (unless (require 'elpaca-autoloads nil t)
    (require 'elpaca)
    (elpaca-generate-autoloads "elpaca" repo)
    (let ((load-source-file-function nil)) (load "./elpaca-autoloads"))))
(add-hook 'after-init-hook #'elpaca-process-queues)
(elpaca `(,@elpaca-order))

;; use-package integration
(elpaca elpaca-use-package
  (elpaca-use-package-mode))

;; Lock file for version pinning (replaces el-get-lock)
;; Generate: M-x elpaca-write-lock-file
;; home-manager のソースに直接書き出すことで手動コピー不要にする
(require 'xdg)
(setopt elpaca-lock-file
        (let ((hm-lock (expand-file-name "home-manager/modules/emacs/elpaca.lock"
                                         (xdg-config-home))))
          (if (file-writable-p hm-lock) hm-lock
            (expand-file-name "elpaca.lock" user-emacs-directory))))

;; elpaca-pull 前に detached HEAD を解消するコマンド
;; ロックファイル復元後は全パッケージが detached HEAD になるため、
;; pull 前にブランチに戻す必要がある (merge は `git merge --ff-only' なので
;; detached のままだと "No current branch" で失敗する)。
;; ブランチはレシピの :branch を優先する。gnu_elpa ミラー (externals/<pkg>) は
;; origin/HEAD が作られず、fork (web-mode の eccube-engine) も pull の fetch までは
;; origin/HEAD が無いことがあるため。
(defun my/git-remote-default-branch ()
  "Return origin's default branch of the repo in `default-directory'.
Set origin/HEAD from the remote when it is missing."
  (let ((ref (lambda ()
               (with-temp-buffer
                 (when (zerop (call-process "git" nil t nil "symbolic-ref" "-q" "--short"
                                            "refs/remotes/origin/HEAD"))
                   (string-remove-prefix "origin/" (string-trim (buffer-string))))))))
    (or (funcall ref)
        (and (zerop (call-process "git" nil nil nil "remote" "set-head" "origin" "--auto"))
             (funcall ref)))))

(defun elpaca-checkout-branches ()
  "Checkout the branch to pull for all queued elpaca source repos.
Use the recipe's :branch, falling back to the remote default branch."
  (interactive)
  (let ((count 0) failed seen)
    (dolist (q (reverse (elpaca--queued)))
      (let* ((e (cdr q))
             (default-directory (elpaca<-source-dir e)))
        (unless (or (member default-directory seen)
                    (not (file-exists-p (expand-file-name ".git" default-directory)))
                    (zerop (call-process "git" nil nil nil "symbolic-ref" "-q" "HEAD")))
          (push default-directory seen)
          (let ((branch (or (plist-get (elpaca<-recipe e) :branch)
                            (my/git-remote-default-branch))))
            (if (and branch (zerop (call-process "git" nil nil nil "checkout" "-q" branch)))
                (setq count (1+ count))
              (push (car q) failed))))))
    (if failed
        (warn "elpaca-checkout-branches: failed for %s" (nreverse failed))
      (message "Checked out branches for %d packages" count))))

;;;; ============================================================
;;;; Base libraries (wait for completion before dependents)
;;;; ============================================================
(use-package compat :ensure t)
(use-package dash :ensure t)
(use-package f :ensure t)
(use-package s :ensure t)
(use-package ht :ensure t)
(use-package spinner :ensure t)
(use-package request :ensure t)
(use-package aio :ensure (:host github :repo "skeeto/emacs-aio"))
(elpaca-wait)

;;;; ============================================================
;;;; Load path & initial settings
;;;; ============================================================

;;; Platform-specific settings

;; macOS NS GUI
(when (featurep 'ns)
  (setopt ns-alternate-modifier 'super)
  (setopt ns-command-modifier 'meta)
  (setopt ns-pop-up-frames nil)
  (setopt mac-allow-anti-aliasing t)
  (setopt mac-frame-tabbing t)
  (keymap-set global-map "<ns-drag-file>" #'ns-find-file)
  ;; font: Menlo + Hiragino Kaku Gothic ProN
  (set-face-attribute 'default nil :family "Menlo" :height 120)
  (set-fontset-font t 'japanese-jisx0208
                    (font-spec :family "Hiragino Kaku Gothic ProN"))
  (set-fontset-font t 'japanese-jisx0212
                    (font-spec :family "Hiragino Kaku Gothic ProN"))
  (setq face-font-rescale-alist '((".*Hiragino.*" . 1.2))))

;; GNU/Linux (WSL2, NixOS)
;; JPDOC をプライマリフォントに使用 (East Asian Ambiguous 文字が全角グリフ)
(when (eq system-type 'gnu/linux)
  ;; variable-pitch / fixed-pitch も静的フォントに固定する。
  ;; generic "Sans Serif" は可変フォント NotoSans[wdth,wght].ttf に解決されるが、
  ;; Emacs の ftcrhb バックエンドは可変フォントを realize できず豆腐になるため
  ;; (about-emacs 等の variable-pitch 表示が崩れる)、静的フォントを明示する。
  (defun my/set-font-linux (frame)
    "Set font for FRAME when it is a graphic display."
    (when (display-graphic-p frame)
      (set-face-attribute 'default frame :family "UDEV Gothic JPDOC" :height 120)
      (set-face-attribute 'variable-pitch frame :family "Noto Sans CJK JP")
      (set-face-attribute 'fixed-pitch frame :family "UDEV Gothic JPDOC")))
  (if (daemonp)
      (add-hook 'after-make-frame-functions #'my/set-font-linux)
    (when (display-graphic-p)
      (set-face-attribute 'default nil :family "UDEV Gothic JPDOC" :height 120)
      (set-face-attribute 'variable-pitch nil :family "Noto Sans CJK JP")
      (set-face-attribute 'fixed-pitch nil :family "UDEV Gothic JPDOC"))))

;; server
(when (display-graphic-p)
  (require 'server)
  (unless (server-running-p)
    (server-start)))

(add-to-list 'load-path (expand-file-name (locate-user-emacs-file "secret.d/")))

;;; exec-path settings
(dolist (dir (list "/sbin" "/usr/sbin" "/bin" "/usr/bin" "/usr/local/bin"
                   "/opt/local/sbin" "/opt/local/bin" "/usr/gnu/bin"
                   (expand-file-name "~/.ghcup/bin")
                   (expand-file-name "~/.cabal/bin")
                   (expand-file-name "~/bin")
                   (expand-file-name "~/.emacs.d/bin")
                   (expand-file-name "~/.local/bin")
                   (expand-file-name "~/.config/claude/local/")))
  (when (and (file-exists-p dir) (not (member dir exec-path)))
    (setenv "PATH" (concat dir ":" (getenv "PATH")))
    (setq exec-path (append (list dir) exec-path))))

;;;; ============================================================
;;;; Japanese input
;;;; ============================================================
(use-package cp5022x
  :ensure (:host github :repo "awasira/cp5022x.el")
  :demand t
  :config
  (define-coding-system-alias 'iso-2022-jp 'cp50220)
  (define-coding-system-alias 'euc-jp 'cp51932))

(set-language-environment "Japanese")
(set-default-coding-systems 'utf-8-unix)
(set-keyboard-coding-system 'utf-8)
(set-terminal-coding-system 'utf-8)
(setq default-process-coding-system '(utf-8 . utf-8))
(setenv "LANG" "ja_JP.UTF-8")

;; locale-eaw EAW-CONSOLE: East Asian Ambiguous 文字 (△→○●■□▲ 等) の幅を設定する
;; https://github.com/hamano/locale-eaw
;;
;; Emacs は日本語の言語環境では CJK 用の char-width-table を使い、Ambiguous を
;; 罫線 (─│) まで含めてすべて幅 2 にする。eaw-console.el はこのうち罫線だけを幅 1 に
;; 戻したテーブル (EAW-CONSOLE 方式。記号は幅 2 のまま) を設定する。
;;
;; GUI フレーム (WSLg) は端末と独立したレンダラなので EAW-CONSOLE を使い、記号を全角で
;; 読みやすく表示する。tty フレームでは端末のセル幅に合わせる必要があるが、noctty /
;; Ghostty 系は uucode のテーブルで Ambiguous を幅 1 に固定していて設定でも変えられない
;; ため、Emacs 既定のテーブル (Ambiguous はすべて幅 1) に戻す。
;;
;; char-width-table はプロセスグローバルでフレームごとには切り替えられないので、GUI と
;; tty のフレームが同居する場合は後から作ったフレームの方針で上書きされる。
;; daemon 起動直後は display-graphic-p が nil なので my/set-font-linux と同じくフックに回す。
;; set-language-environment が char-width-table をリセットするため、その後に実行する
(defun my/apply-char-width-table (&optional frame)
  "FRAME (既定は選択中のフレーム) に応じて `char-width-table' を設定する。
GUI フレームでは locale-eaw EAW-CONSOLE (記号は幅 2、罫線は幅 1)、tty フレームでは
Emacs 既定 (East Asian Ambiguous はすべて幅 1) を使う。"
  (if (display-graphic-p (or frame (selected-frame)))
      (load (expand-file-name (locate-user-emacs-file "site-lisp/eaw-console")) t t)
    (use-default-char-width-table)))

(if (daemonp)
    (add-hook 'after-make-frame-functions #'my/apply-char-width-table)
  (my/apply-char-width-table))

;; GNOME + Wayland (k-2) では ibus が常駐しており、入力ソースに ibus-skk が
;; 選ばれた状態だと Emacs にプリエディットが送り込まれて nskk が使えなくなる。
;; emacs-wrapper が設定する GTK_IM_MODULE / XMODIFIERS はそれぞれ GTK の IM モジュール
;; 選択と X11 の XIM 用で、pgtk ビルド (emacs30-pgtk) + Wayland では GNOME Shell が
;; text-input-v3 プロトコル経由で直接繋ぐため効かない。そこで Emacs 側で
;; GtkIMContext 自体を切り、キーイベントを ibus を介さず直接受け取る。
;; ibus の設定 (入力ソース一覧や ibus-skk の辞書設定) には手を入れないので、
;; 他のアプリケーションでの ibus-skk の利用は従来どおり。
;;
;; `pgtk-use-im-context' はフレーム未作成の状態では "Frames are not in use or not
;; initialized" で失敗する (early-init.el からは呼べない) ため、フレーム生成後の
;; フックから呼ぶ。daemon 起動時は最初の emacsclient -c まで遅延する。
(defun my/pgtk-disable-im-context (&optional frame)
  "FRAME (既定は選択中のフレーム) の GtkIMContext を無効化する。
pgtk フレーム以外 (X11 の `x' や tty の `t') では何もしないので、
WSL の非 pgtk 構成に読み込まれても無害。"
  (let ((frame (or frame (selected-frame))))
    (when (and (fboundp 'pgtk-use-im-context)
               (eq (framep frame) 'pgtk))
      (pgtk-use-im-context nil (frame-terminal frame)))))

(add-hook 'window-setup-hook #'my/pgtk-disable-im-context)
(add-hook 'after-make-frame-functions #'my/pgtk-disable-im-context)

;; nskk は upstream で *.el を src/ サブディレクトリに移動したため、
;; elpaca のデフォルト :files では nskk.el が見つからずビルドが失敗する。
;; src/*.el を明示的にビルド対象に加える。
(use-package nskk
  :ensure (:host github :repo "takeokunn/nskk.el" :branch "main"
           :files ("src/*.el")
           :build (:not elpaca-build-autoloads))
  :demand t
  ;; ddskk の (global-set-key "\C-x\C-j" 'skk-mode) と等価。
  ;; C-j はグローバルに束縛しない: nskk 無効時は素の改行に戻る。
  ;; nskk 有効時の C-j は nskk-mode-map で nskk-kakutei に差し替える。
  ;;
  ;; 以前は ■かな/■カナ待機中の改行挿入・ひらがな復帰を握り潰す
  ;; my/nskk-kakutei を挟んでいたが、upstream の ddskk 互換対応
  ;; (kakutei-action/2 の hiragana-idle / katakana-idle が no-action) で
  ;; `nskk-kakutei' 自体が ddskk の `skk-kakutei' と同じ挙動になったため撤去した。
  :bind (("C-x C-j" . nskk-toggle-mode)
         :map nskk-mode-map
         ("C-j" . nskk-kakutei))
  :custom
  (nskk-dict-user-dictionary-file (concat external-directory "nskk/jisyo"))
  ;; ddskk の skk-mode 同様、有効化したら直接ひらがな入力に入る (既定は 'ascii)。
  (nskk-state-default-mode 'hiragana)
  ;; 辞書本体は skkserv (yaskkserv2) に逃がし、Emacs ヒープには載せない。
  ;; nskk は全システム辞書を起動時にトライ索引 (nskk--prolog-trie-indices) へ
  ;; 全件展開するため、SKK-JISYO.all (50 万件) で索引が ~650MiB に膨張し、
  ;; full GC が 20-50 秒かかっていた。system-dict を nil + ja-dic 無効にすると
  ;; in-memory 辞書はユーザー辞書 (学習語) のみになりヒープが激減する。
  ;; 変換は skkserv を第一ソースとして引く (nskk-henkan.el の optional-server-lookup)。
  ;; サーバ未起動のホストではユーザー辞書のみに縮退する (接続は live-p で fast-fail)。
  (nskk-dict-system-dictionary-files nil)
  (nskk-dict-use-ja-dic nil)
  (nskk-server-enable t)
  (nskk-server-host "localhost")
  (nskk-server-portnum 1178)
  ;; yaskkserv2 を --midashi-utf8 で起動し、SKK-JISYO.all.utf8 (EUC-JP では
  ;; 表現できない文字を含む) を UTF-8 でワイヤ送受信する。既定の euc-jp だと
  ;; 文字化けするため utf-8 に合わせる (nskk-server.el の coding-system-for-read/write)。
  (nskk-server-coding-system 'utf-8)
  (nskk-show-tooltip t)
  (nskk-use-color-cursor t)
  (nskk-converter-auto-start-henkan t)
  (nskk-henkan-show-candidates-nth 5)
  ;; --- user 辞書を server 候補とマージする (ddskk 風) ---
  ;; 既定 (nil) の exact 検索は kakutei辞書 → server → local(user辞書) の排他
  ;; フォールバックで、server がヒットすると user 辞書 (登録語・学習語) が
  ;; マージされず無視される。t にすると local を先に引き server 候補と user 優先で
  ;; マージ・重複排除する (ddskk の skk-search-prog-list 相当)。
  ;; かつて my/nskk-* で nskk-core-search を再定義していたが、nskk PR #51
  ;; (5a06ca5) で upstream 化されたため公式オプションに移行。
  (nskk-search-merge-user-dict-with-server t)
  ;; --- 学習データの永続化 (ddskk の個人辞書学習に相当) ---
  ;; learning-score (頻度) / study-association (文脈) を初回 nskk--enable 時に
  ;; ロードし kill-emacs-hook で保存する。既定 t のため設定は不要だが方針を
  ;; 明示するため記載。かつて my/nskk-load/save-learning-data で自前補完して
  ;; いたが、nskk PR #50 (5a06ca5) で upstream 化されたため撤去。
  (nskk-search-auto-save-learning t)
  :config
  ;; study (文脈学習) は nskk 本体が require しない。nskk--enable の
  ;; (featurep 'nskk-study) 判定で永続化対象に含めるため、初回有効化より前に
  ;; 明示 require する (learning-score のみなら不要)。
  (require 'nskk-study nil t)
  ;; nskk の入力モード表示は minor-mode lighter として実装されているが
  ;; (nskk.el の `:lighter (:eval (nskk-modeline-indicator))')、doom-modeline は
  ;; minor-mode lighter を描画しない (doom-modeline-minor-modes nil) ため
  ;; 画面に出ない。lsp-bridge と同じ方針で mode-line-misc-info へ積み、
  ;; doom-modeline の misc-info セグメント経由で描画させる。
  ;; `nskk-mode' を条件に置いているので無効なバッファでは何も出ない。
  ;; doom-modeline を切ると lighter と二重に出るが、常用構成では有効なため許容する。
  (add-to-list 'mode-line-misc-info
               '(nskk-mode (:eval (nskk-modeline-indicator)))
               t))

(elpaca-wait)

;;;; ============================================================
;;;; Global key-bindings
;;;; ============================================================
(global-unset-key (kbd "C-M-t"))
(global-unset-key (kbd "C-z"))
(global-unset-key (kbd "C-\\"))
(bind-keys ("M-g" . goto-line)
           ("C-t" . other-window)
           ("C-z C-u" . other-frame)
           ("C-M-g" . end-of-buffer)
           ("C-M-j" . next-line)
           ("C-M-k" . previous-line)
           ("C-M-h" . backward-char)
           ("C-M-l" . forward-char))

;;;; ============================================================
;;;; Scroll settings
;;;; ============================================================
;; mwheel の既定は C-<wheel> / C-M-<wheel> でフォントを拡大縮小する
;; (`mouse-wheel-text-scale' / `mouse-wheel-global-text-scale')。
;; トラックパッドだと Ctrl を押したままの僅かなスクロールで発火して扱いづらいので外す。
;; フォントサイズの変更は組み込みの `text-scale-adjust' (C-x C-+ / C-x C-- / C-x C-0、
;; 以後 + - 0 で連続操作) と `global-text-scale-adjust' (C-x C-M-+ 等) を使う。
;; `setopt' で :set (`mouse-wheel-change-button') が走り、既存の束縛も張り替わる。
(setopt mouse-wheel-scroll-amount '(1 ((shift) . hscroll) ((meta) . nil)))

(use-package ultra-scroll
  :ensure (:host github :repo "jdtsmith/ultra-scroll" :branch "main")
  :init
  (setq scroll-conservatively 3
        scroll-margin 0)
  :hook (emacs-startup
         . (lambda ()
             (setopt pixel-scroll-precision-interpolation-total-time 0.15)
             (ultra-scroll-mode 1)

             ;; emacs-inertial-scroll 風: ウィンドウの1/3をスムーススクロール
             (defun my/scroll-down-smoothly ()
               "Scroll down smoothly by 1/3 of window height."
               (interactive)
               (pixel-scroll-precision-interpolate
                (- (/ (window-text-height nil t) 3)) nil 1))
             (defun my/scroll-up-smoothly ()
               "Scroll up smoothly by 1/3 of window height."
               (interactive)
               (pixel-scroll-precision-interpolate
                (/ (window-text-height nil t) 3) nil 1))
             (global-set-key (kbd "C-v") 'my/scroll-down-smoothly)
             (global-set-key (kbd "M-v") 'my/scroll-up-smoothly))))

;;;; ============================================================
;;;; Clipboard (pgtk / wl-clipboard)
;;;; ============================================================
;; see http://cha.la.coocan.jp/wp/2024/05/05/post-1300/
(if (featurep 'pgtk)
    (if (and (zerop (call-process "which" nil nil nil "wl-copy"))
             (zerop (call-process "which" nil nil nil "wl-paste")))
        ;; credit: yorickvP on Github
        ;; see https://gist.github.com/yorickvP/6132f237fbc289a45c808d8d75e0e1fb
        (progn
          (setq wl-copy-process nil)
          (defun wl-copy (text)
            (setq wl-copy-process (make-process :name "wl-copy"
                                                :buffer nil
                                                :command '("wl-copy" "-f" "-n")
                                                :connection-type 'pipe
                                                :noquery t))
            (process-send-string wl-copy-process text)
            (process-send-eof wl-copy-process))
          (defun wl-paste ()
            (if (and wl-copy-process (process-live-p wl-copy-process))
                nil
              (when (executable-find "wl-paste")
                (shell-command-to-string "type -a wl-paste > /dev/null 2>&1 && wl-paste -n | tr -d \r"))))
          (setq interprogram-cut-function 'wl-copy)
          (setq interprogram-paste-function 'wl-paste))))

;;;; ============================================================
;;;; Built-in settings
;;;; ============================================================
(use-package emacs
  :ensure nil
  :config
  (setopt enable-recursive-minibuffers t)
  (setopt cua-enable-cua-keys nil)

  ;; backup files
  (add-to-list 'backup-directory-alist (cons "\\.*$" (expand-file-name "~/.bak/")))
  (setopt delete-old-versions t
         make-backup-files t
         version-control t)

  ;; show-paren
  (show-paren-mode 1)

  ;; visible-bell
  (setopt visible-bell t)

  ;; whitespace
  (setopt whitespace-style '(face trailing tabs spaces space-mark tab-mark))
  (setopt whitespace-display-mappings nil)
  (setopt whitespace-trailing-regexp  "\\([ \u00A0]+\\)$")
  (setopt whitespace-space-regexp "\\(\u3000+\\)")
  (setopt whitespace-global-modes
          '(not dired-mode tar-mode magit-log-mode magit-diff-mode mew-draft-mode))
  (global-whitespace-mode t)

  ;; hl-line
  ;; see also http://rubikitch.com/2015/05/14/global-hl-line-mode-timer/
  (global-hl-line-mode 0)
  (defun global-hl-line-timer-function ()
    (global-hl-line-unhighlight-all)
    (let ((global-hl-line-mode t))
      (global-hl-line-highlight)))
  (setq global-hl-line-timer
        (run-with-idle-timer 0.1 t 'global-hl-line-timer-function))

  ;; line/column numbers
  (line-number-mode -1)
  (column-number-mode 1)
  (size-indication-mode 1)
  (global-display-line-numbers-mode t)

  ;; uniquify
  (setopt uniquify-buffer-name-style 'post-forward-angle-brackets)
  (setopt uniquify-ignore-buffers-re "*[^*]+*")


  ;; indent
  (setq-default indent-tabs-mode nil)

  ;; misc
  (setopt indicate-empty-lines t)
  (setopt isearch-lax-whitespace nil)
  (setopt mouse-yank-at-point t)
  (setopt select-enable-clipboard t)
  (setopt select-enable-primary t)
  (setopt save-interprogram-paste-before-kill t)
  (delete-selection-mode 1)

  ;; XXX allow remembering risky and safe variables
  ;; see https://emacs.stackexchange.com/a/44604
  (defun risky-local-variable-p (sym &optional _ignored) nil)
  (defun safe-local-variable-p (sym val) t)

  ;; Emacs 31.1 の newcomers-presets テーマ (etc/themes/) 由来。
  ;; テーマを load-theme で丸ごと有効にすると setopt で設定した値が上書きされ
  ;; (completion-styles が orderless から basic/emacs22/flex に戻る)、
  ;; prog-mode-hook に flymake/flyspell が入って flycheck と二重になる。
  ;; そのため衝突しない項目だけを個別に採る。
  (context-menu-mode 1)
  (setopt frame-resize-pixelwise t
          window-resize-pixelwise t
          shell-command-prompt-show-cwd t
          compilation-scroll-output 'first-error)

  ;; treesit
  (setopt treesit-font-lock-level 4)

  ;; editor
  (setenv "EDITOR" "emacsclient"))

;; EasyPG (*.gpg の透過的な復号) のパスフレーズをミニバッファで受け取る。
;; gpg-agent の pinentry は pinentry-tty (modules/wsl/default.nix) で、GUI の Emacs から
;; 呼ぶと入力端末が無く即失敗し `Decryption failed' になる。loopback には gpg-agent 側の
;; allow-loopback-pinentry が要る (設定済み)。dotfiles 時代は Mew の mew-config.el が
;; 起動時に epa-pinentry-mode を設定していたが、Mew の撤去 (2026-04) で一緒に消えていた。
(use-package epg
  :ensure nil
  :defer t
  :custom
  (epg-pinentry-mode 'loopback))

(use-package view
  :ensure nil
  :custom
  (view-read-only t)
  :hook (view-mode . (lambda ()
                       (auto-revert-mode 1)
                       (setq-local line-move-visual nil)))
  :mode ("\\.log\\'" . view-mode)
  :bind (:map view-mode-map
         ("h" . backward-word)
         ("l" . forward-word)
         ("j" . next-line)
         ("k" . previous-line)
         (" " . scroll-up)
         ("b" . scroll-down)))

(use-package dired
  :ensure nil
  :defer t
  :custom
  (dired-bind-jump nil)
  (dired-dwim-target t)
  (dired-auto-revert-buffer t)
  :config
  (require 'dired-x)
  :bind (:map dired-mode-map
         ("C-t" . other-window)
         ("r" . wdired-change-to-wdired-mode)))

(use-package ediff
  :ensure nil
  :defer t
  :custom
  (ediff-window-setup-function 'ediff-setup-windows-plain))

(use-package browse-url
  :ensure nil
  :defer t
  :config
  ;; WSL では browse-url の既定経路 (browse-url-default-browser → xdg-open) が
  ;; WSLg 上の Linux ブラウザを起動してしまい、Windows 側の既定ブラウザに渡らない。
  ;; xdg-open は DE を検出できた場合 $BROWSER を見ずに .desktop 側へ振るため。
  ;; そこで BROWSER が指すコマンド (modules/wsl では wsl-open) を
  ;; browse-url から直接叩く。BROWSER 未設定のホスト (k-2 等) では既定のまま。
  ;; BROWSER は XDG 仕様上 ":" 区切りのリストになり得るので xdg-open と同じく
  ;; 順に試し、実体のあるものを採る (wslview が消えていた事例があるため
  ;; executable-find は必須)。どれも無ければ既定経路にフォールバックする。
  (when-let* ((program (seq-some #'executable-find
                                 (split-string (or (getenv "BROWSER") "") ":" t))))
    (setopt browse-url-browser-function #'browse-url-generic
            browse-url-generic-program program)))

(use-package jka-cmpr-hook
  :ensure nil
  :config
  ;; auto-compression-mode は拡張子だけで圧縮形式を決めるため、OWASP ZAP の
  ;; Zest スクリプト (*.zst、中身は平文 JSON) を zstd に渡して
  ;; "unsupported format" で開けない。既存のローカルファイルは先頭バイトを
  ;; jka-compr-compression-info-list のマジックバイトと照合し、一致しなければ
  ;; 非圧縮として扱う (保存時も再圧縮しない)。新規ファイル・空ファイル・
  ;; マジックバイト未定義の形式 (.lzma)・リモートファイルは従来どおり。
  ;;
  ;; 保存時はバックアップ作成 (既定はリネーム) で元ファイルが消えた状態で
  ;; write-region が呼ばれ、先頭バイトを読めず新規ファイル扱い = 圧縮されて
  ;; しまう。そこで訪問時の判定をバッファローカルに残し、ファイルが無いときは
  ;; それを見る。
  (defvar-local my/jka-compr-plain nil
    "非 nil なら、圧縮拡張子だが中身が非圧縮のファイルを訪問している。")
  (put 'my/jka-compr-plain 'permanent-local t)

  (defun my/jka-compr-uncompressed-p (filename info)
    "INFO の圧縮形式なのに FILENAME の先頭がマジックバイトと一致しなければ非 nil。"
    (when-let* ((magic (jka-compr-info-file-magic-bytes info))
                ((not (string-empty-p magic)))
                ((not (file-remote-p filename)))
                ((file-regular-p filename))
                ((file-readable-p filename))
                (head (with-temp-buffer
                        (set-buffer-multibyte nil)
                        (let ((file-name-handler-alist nil))
                          (insert-file-contents-literally
                           filename nil 0 (length magic)))
                        (buffer-string)))
                ((not (string-empty-p head))))
      (not (string-prefix-p magic head))))

  (defun my/jka-compr-ignore-uncompressed (orig filename)
    (let ((info (funcall orig filename)))
      (if (and info
               (if (file-exists-p filename)
                   (my/jka-compr-uncompressed-p filename info)
                 (when-let* ((buf (get-file-buffer filename)))
                   (buffer-local-value 'my/jka-compr-plain buf))))
          nil
        info)))
  (advice-add 'jka-compr-get-compression-info
              :around #'my/jka-compr-ignore-uncompressed)

  ;; advice を通すと平文判定済みのファイルは nil になるので、拡張子での
  ;; 照合は jka-compr-get-compression-info と同じ処理を自前で行う。
  (defun my/jka-compr-mark-plain ()
    (when-let* ((filename buffer-file-name)
                (info (let ((case-fold-search nil)
                            (name (file-name-sans-versions filename)))
                        (seq-find (lambda (x)
                                    (string-match-p (jka-compr-info-regexp x) name))
                                  jka-compr-compression-info-list))))
      (setq my/jka-compr-plain (my/jka-compr-uncompressed-p filename info))))
  (add-hook 'find-file-hook #'my/jka-compr-mark-plain))

;; 以下 3 つも newcomers-presets 由来 (いずれも Emacs 同梱、既定は無効)。
(use-package saveplace
  :ensure nil
  :hook (after-init . save-place-mode))

(use-package which-key
  :ensure nil
  :hook (after-init . which-key-mode))

(use-package editorconfig
  :ensure nil
  :hook (after-init . editorconfig-mode))

;;;; ============================================================
;;;; Theme & UI
;;;; ============================================================
(use-package doom-themes
  :ensure t
  :config
  (load-theme 'doom-solarized-light t))

(use-package nerd-icons
  :ensure (:host github :repo "rainstormstudio/nerd-icons.el" :branch "main")
  :config
  (setf (alist-get "php" nerd-icons-extension-icon-alist)
        '(nerd-icons-sucicon "nf-seti-php" :face nerd-icons-lpurple))
  (push '("tpl" nerd-icons-sucicon "nf-seti-smarty" :face nerd-icons-yellow)
        nerd-icons-extension-icon-alist)
  (push '("twig" nerd-icons-sucicon "nf-seti-twig" :face nerd-icons-lgreen)
        nerd-icons-extension-icon-alist))

(use-package shrink-path
  :ensure (:host github :repo "zbelial/shrink-path.el"))

(use-package doom-modeline
  :ensure t
  :hook (after-init . doom-modeline-mode)
  :custom
  (doom-modeline-vcs-max-length 999)
  (doom-modeline-buffer-file-name-style 'buffer-name))

(use-package symbol-overlay
  :ensure (:host github :repo "wolray/symbol-overlay")
  :bind ("M-i" . symbol-overlay-put))

;;;; ============================================================
;;;; Frame size utilities
;;;; ============================================================
(defvar normal-frame-width 82)
(defvar wide-frame-width 175)
(defvar toggle-frame-flag t)

(defun frame-size-greater-p ()
  (< (+ (/ (- wide-frame-width normal-frame-width) 2) normal-frame-width)
     (frame-width (selected-frame))))

(defun normal-size-frame ()
  "Resize to normal size frame."
  (interactive)
  (setq toggle-frame-flag t)
  (set-frame-width (selected-frame) normal-frame-width))

(defun wide-size-frame ()
  "Resize to wide size frame."
  (interactive)
  (setq toggle-frame-flag nil)
  (set-frame-width (selected-frame) wide-frame-width))

(defun toggle-size-frame ()
  "toggle frame size."
  (interactive)
  (cond ((frame-size-greater-p) (normal-size-frame))
        ((wide-size-frame))))

(defun toggle-fullscreen ()
  (interactive)
  (if (frame-parameter nil 'fullscreen)
      (set-frame-parameter nil 'fullscreen nil)
    (set-frame-parameter nil 'fullscreen 'fullscreen)))

(defun change-frame-height-up ()
  (interactive)
  (set-frame-height (selected-frame) (+ (frame-height (selected-frame)) 1)))
(defun change-frame-height-down ()
  (interactive)
  (set-frame-height (selected-frame) (- (frame-height (selected-frame)) 1)))
(defun change-frame-width-up ()
  (interactive)
  (set-frame-width (selected-frame) (+ (frame-width (selected-frame)) 1)))
(defun change-frame-width-down ()
  (interactive)
  (set-frame-width (selected-frame) (- (frame-width (selected-frame)) 1)))

(bind-keys ("C-z C-a" . toggle-fullscreen)
           ("C-z C-z" . toggle-size-frame))

;;;; ============================================================
;;;; Completion framework (vertico, consult, marginalia, orderless, embark)
;;;; ============================================================
(use-package orderless
  :ensure (:host github :repo "oantolin/orderless")
  :custom
  (completion-styles '(orderless))
  (completion-category-defaults nil)
  (completion-category-overrides nil))

(use-package marginalia
  :ensure (:host github :repo "minad/marginalia" :branch "main")
  :hook (after-init . marginalia-mode))

(use-package consult
  :ensure (:host github :repo "minad/consult" :branch "main")
  :bind (("C-;" . consult-buffer)
         ([remap goto-line] . consult-goto-line)
         ("C-M-s" . consult-line)
         ("C-x C-d" . consult-dir)
         ("C-z l" . consult-ls-git))
  :custom
  (consult-narrow-key ">")
  (consult-widen-key "<")
  (consult-preview-key "M-.")
  :config
  (consult-customize
   consult-ripgrep
   consult-grep
   consult-git-grep
   consult-bookmark consult-recent-file consult-xref
   :preview-key "C-."))

(use-package embark
  :ensure (:host github :repo "oantolin/embark")
  :bind ("C-," . embark-act))

(use-package embark-consult
  :ensure (:host github :repo "oantolin/embark" :files ("embark-consult.el"))
  :after (embark consult)
  :bind (:map embark-file-map
         ("s" . sudo-edit)))

(use-package savehist
  :ensure nil
  :hook (after-init . savehist-mode)
  :custom
  (savehist-additional-variables
   '(kill-ring log-edit-comment-ring search-ring regexp-search-ring)))

(use-package vertico
  :ensure (:host github :repo "minad/vertico" :branch "main"
           :files ("*.el" "extensions/*.el"))
  :hook ((after-init . vertico-mode)
         (minibuffer-setup . vertico-repeat-save))
  :bind (("C-z C-r" . vertico-repeat)
         :map vertico-map
         ("C-l" . vertico-directory-up)
         ("C-j" . vertico-directory-enter)
         ("M-v" . vertico-next-group)
         ("C-v" . vertico-previous-group))
  :custom
  (vertico-count 20)
  (read-file-name-completion-ignore-case t)
  (read-buffer-completion-ignore-case t)
  (completion-ignore-case t))

(use-package consult-ls-git
  :ensure (:host github :repo "rcj/consult-ls-git" :branch "main"))

;; M-x consult-flycheck は autoload されるので起動時には読み込まない
;; (読み込むと flycheck ごと require される。flycheck 側も :defer t)。
(use-package consult-flycheck
  :ensure (:host github :repo "minad/consult-flycheck" :branch "main")
  :defer t)

(use-package consult-dir
  :ensure (:host github :repo "karthink/consult-dir"))

(use-package consult-tramp
  :ensure (:host github :repo "Ladicle/consult-tramp" :branch "main")
  :defer t
  :custom
  (consult-tramp-method "sshx"))

(use-package sudo-edit
  :ensure (:host github :repo "nflath/sudo-edit"))

(use-package wgrep
  :ensure t
  :custom
  (wgrep-enable-key "r"))

;;;; ============================================================
;;;; Editing support
;;;; ============================================================
(use-package migemo
  :ensure t
  :if (file-exists-p (concat external-directory "migemo/dict/utf-8/migemo-dict"))
  :hook (isearch-mode . migemo-init)
  :custom
  (migemo-dictionary (concat external-directory "migemo/dict/utf-8/migemo-dict"))
  (migemo-command "cmigemo")
  (migemo-options '("-q" "--emacs" "-i" "\a"))
  (migemo-user-dictionary nil)
  (migemo-regex-dictionary nil)
  (migemo-use-pattern-alist t)
  (migemo-use-frequent-pattern-alist t)
  (migemo-pattern-alist-length 10000)
  (migemo-coding-system 'utf-8-unix))

(use-package visual-regexp
  :ensure t
  :bind ("M-%" . vr/query-replace))

(use-package undo-tree
  :ensure (:host github :repo "emacsmirror/undo-tree")
  :hook (after-init . global-undo-tree-mode)
  :custom
  (undo-tree-visualizer-timestamps t)
  (undo-tree-visualizer-diff t)
  (undo-tree-auto-save-history t)
  (undo-tree-enable-undo-in-region t)
  (undo-tree-history-directory-alist `(("." . ,(expand-file-name "undo-tree" user-emacs-directory)))))

(use-package easy-kill
  :ensure (:host github :repo "leoliu/easy-kill"))

;; Copy menu with transient (M-w)
(defun my/copy-buffer-file-name ()
  "Copy full path to kill ring."
  (interactive)
  (if-let* ((f (buffer-file-name)))
      (progn (kill-new f) (message "Copied: %s" f))
    (message "Buffer has no file")))

(defun my/copy-buffer-file-name-nondirectory ()
  "Copy file name only to kill ring."
  (interactive)
  (if-let* ((f (buffer-file-name)))
      (let ((name (file-name-nondirectory f)))
        (kill-new name) (message "Copied: %s" name))
    (message "Buffer has no file")))

(defun my/copy-buffer-directory ()
  "Copy directory to kill ring."
  (interactive)
  (if-let* ((f (buffer-file-name)))
      (let ((dir (file-name-directory f)))
        (kill-new dir) (message "Copied: %s" dir))
    (message "Buffer has no file")))

(defun my/copy-buffer-file-name-with-line ()
  "Copy file:line format to kill ring."
  (interactive)
  (if-let* ((f (buffer-file-name)))
      (let ((loc (format "%s:%d" f (line-number-at-pos))))
        (kill-new loc) (message "Copied: %s" loc))
    (message "Buffer has no file")))

(defun my/copy-or-menu ()
  "Copy region if active, otherwise show copy menu."
  (interactive)
  (if (use-region-p)
      (kill-ring-save (region-beginning) (region-end))
    (if (fboundp 'my/copy-dwim)
        (my/copy-dwim)
      (message "Copy menu not available. Run M-x magit-status to load transient first."))))

(bind-key "M-w" #'my/copy-or-menu)

(use-package expand-region
  :ensure t
  :bind ("C-=" . er/expand-region)
  :custom
  (shift-select-mode nil))

(use-package multiple-cursors
  :ensure t
  :bind ("<C-M-return>" . mc/edit-lines))

(use-package prettier-js
  :ensure t)

;;;; ============================================================
;;;; SQL
;;;; ============================================================
(use-package sql-indent
  :ensure (:host github :repo "alex-hhh/emacs-sql-indent")
  :hook (sql-mode . (lambda ()
                      (setq-local sql-product 'sqlite)
                      (sql-indent-enable)
                      (setq-local sqlind-basic-offset 4))))

;;;; ============================================================
;;;; org-mode
;;;; ============================================================
(use-package org
  :ensure nil
  :defer t
  :custom
  (org-directory (concat external-directory "howm/"))
  (org-return-follows-link t)
  (org-startup-folded nil)
  (org-startup-truncated nil))

;;;; ============================================================
;;;; Git / Magit
;;;; ============================================================
(use-package transient
  :ensure t
  :config
  (transient-define-prefix my/copy-dwim ()
    "Select what to copy."
    [["File Info"
      ("f" "Full path" my/copy-buffer-file-name :transient nil)
      ("n" "File name only" my/copy-buffer-file-name-nondirectory :transient nil)
      ("d" "Directory" my/copy-buffer-directory :transient nil)
      ("l" "File:line" my/copy-buffer-file-name-with-line :transient nil)]
     ["Text (easy-kill)"
      ("w" "Word" (lambda () (interactive) (easy-kill ?w)) :transient nil)
      ("s" "Symbol" (lambda () (interactive) (easy-kill ?s)) :transient nil)
      ("L" "Line" (lambda () (interactive) (easy-kill ?l)) :transient nil)
      ("-" "Defun" (lambda () (interactive) (easy-kill ?-)) :transient nil)]]))

(use-package magit
  :ensure t
  :bind ("C-z m" . magit-status)
  :config
  (defun visit-gh-pull-request (repo)
    "Visit the current branch's PR on Github."
    (interactive)
    (message repo)
    (browse-url
     (format "https://github.com/%s/pull/new/%s"
             (replace-regexp-in-string
              "\\.git$" ""
              (replace-regexp-in-string
               "\\`.+github\\.com.\\(.+\\)\\(\\.git\\)?\\'" "\\1"
               repo))
             (magit-get-current-branch))))

  (defun visit-bb-pull-request (repo)
    (message repo)
    (browse-url
     (format "https://bitbucket.org/%s/pull-request/new?source=%s&t=1"
             (replace-regexp-in-string
              "\\`.+bitbucket\\.org.\\(.+\\)\\.git\\'" "\\1"
              repo)
             (magit-get-current-branch))))

  (defun endless/visit-pull-request-url ()
    "Visit the current branch's PR on Github."
    (interactive)
    (let ((repo (magit-get "remote" (magit-get-remote) "url")))
      (if (not repo)
          (setq repo (magit-get "remote" (magit-get-push-remote) "url")))
      (if (string-match "github\\.com" repo)
          (visit-gh-pull-request repo)
        (visit-bb-pull-request repo))))

  (setopt magit-diff-refine-hunk t)
  (add-to-list 'magit-process-password-prompt-regexps "^パスフレーズを入力: ?$")
  (remove-hook 'server-switch-hook 'magit-commit-diff)
  :bind (:map magit-mode-map
         ("v" . endless/visit-pull-request-url)
         :map magit-log-mode-map
         ("j" . magit-section-forward)
         ("k" . magit-section-backward)))

;; magit と同じリポジトリを共有する依存。依存任せにせず magit の直後で宣言する。
;; elpaca は共有リポジトリの clone 完了を 1 回だけ通知するので、nix-mode 等の依存として
;; 後から登録され、それが magit の clone 完了後・checkout 完了前だと、通知を取りこぼして
;; 永久に待つ (新規導入のときだけ、タイミング次第で起きる)。同じキューで最初から登録して
;; おけば必ず clone 完了前に待ち始める。magit より前に置くと効かない
(elpaca magit-section)

(use-package smerge-mode
  :ensure nil
  :defer t
  :bind (:map smerge-mode-map
         ("M-n" . smerge-next)
         ("M-p" . smerge-prev)))

;;;; ============================================================
;;;; howm
;;;; ============================================================
(use-package howm
  :ensure t
  :init
  (defvar howm-menu-lang 'ja)
  (defvar howm-view-title-header "Title:")
  :custom
  (howm-directory (concat external-directory "howm/"))
  (howm-file-name-format "%Y/%m/%Y-%m-%d-%H%M%S.md")
  (howm-keyword-file (locate-user-emacs-file ".howm-keys"))
  (howm-history-file (locate-user-emacs-file ".howm-history"))
  (howm-menu-schedule-days-before 30)
  (howm-menu-schedule-days 30)
  (howm-menu-expiry-hours 2)
  (howm-menu-refresh-after-save nil)
  (howm-refresh-after-save nil)
  (howm-list-all-title t)
  (howm-schedule-menu-types "[!@\+]")
  (howm-view-use-grep t)
  (howm-process-coding-system 'utf-8-unix)
  (howm-todo-menu-types "[-+~!]")
  (howm-view-grep-command "rg")
  (howm-view-grep-option "-nH --no-heading --color never")
  (howm-view-grep-extended-option nil)
  (howm-view-grep-fixed-option "-F")
  (howm-view-grep-expr-option nil)
  (howm-view-grep-file-stdin-option nil)
  :bind (("C-z c" . howm-create)
         ("C-z s" . consult-howm-do-ag)
         :map howm-mode-map
         ("C-c C-q" . howm-save-and-kill-buffer))
  :config
  (setq howm-template
        (concat howm-view-title-header
                " %title%cursor\n"
                "Date: %date\n\n"
                "%file\n\n"
                "<!--\n"
                "  Local Variables:\n"
                "  mode: gfm\n"
                "  coding: utf-8-unix\n"
                "  End:\n"
                "-->\n"))
  (defun howm-save-and-kill-buffer ()
    "Kill buffer when exiting from howm-mode, deleting empty files."
    (interactive)
    (let ((file-name (buffer-file-name)))
      (when (and file-name (string-suffix-p ".md" file-name))
        (if (save-excursion
              (goto-char (point-min))
              (re-search-forward "[^ \t\r\n]" nil t))
            (howm-save-buffer)
          (set-buffer-modified-p nil)
          (when (file-exists-p file-name)
            (delete-file file-name)
            (message "(Deleted %s)" (file-name-nondirectory file-name))))
        (kill-buffer nil))))
  (defun consult-howm-do-ag ()
    (interactive)
    (consult-ripgrep howm-directory)))

;; see https://stackoverflow.com/a/384346
(defun rename-file-and-buffer (new-name)
  "Renames both current buffer and file it's visiting to NEW-NAME."
  (interactive "sNew name: ")
  (let ((name (buffer-name))
        (filename (buffer-file-name)))
    (if (not filename)
        (message "Buffer '%s' is not visiting a file!" name)
      (if (get-buffer new-name)
          (message "A buffer named '%s' already exists!" new-name)
        (progn
          (rename-file filename new-name 1)
          (rename-buffer new-name)
          (set-visited-file-name new-name)
          (set-buffer-modified-p nil))))))


;;;; ============================================================
;;;; Markdown
;;;; ============================================================
(use-package markdown-mode
  :ensure t
  :mode (("\\.\\(markdown\\|md\\)\\'" . gfm-mode))
  :custom
  (markdown-fontify-code-blocks-natively t)
  (markdown-indent-on-enter 'indent-and-new-item)
  ;; C-c C-c o (markdown-open) を mo 連携に差し替える。関数を指定した場合
  ;; markdown-open は save-buffer を呼ばないため、保存は my/mo-open 側で行う。
  (markdown-open-command #'my/mo-open)
  :bind (:map markdown-mode-map
         ("<S-tab>" . markdown-shifttab)
         ("C-c C-v" . my/mo-open)))

;;;; ------------------------------------------------------------
;;;; mo (k1LoW/mo) — Markdown をブラウザで表示するローカルサーバ
;;;; ------------------------------------------------------------
;; home.nix の mo-viewer で導入 (バイナリ名は `mo`)。既定ポート 6275 に単一
;; サーバが常駐し、以降の `mo FILE` は同じセッションへファイルを追加していく。
;;
;; mo 側の性質と、それに合わせた設計方針:
;;   - 開いたファイルは fsnotify で監視され、保存するたびにブラウザが自動再描画
;;     される。よって Emacs 側に「プレビュー再生成」の仕組みは不要で、
;;     一度開いた後は普通に C-x C-s するだけでよい。
;;   - --json は「そのファイル専用の URL」(…/?file=<hash>) を返す。ブラウザ起動を
;;     mo 任せにするとグループ先頭が開かれるだけなので、--no-open で抑止して
;;     URL を受け取り、Emacs の browse-url で対象ファイルへ直接ジャンプさせる。
;;   - --target でタブグループを分けられるので、project ルート名を割り当てる。
;;   - 標準入力からも読めるため、ファイルを訪問していないバッファやリージョンの
;;     一時プレビューに使える (ただし実ファイルが無いのでライブリロードは効かない)。
;;
;; --json 指定時、JSON は stdout に出て進捗メッセージは stderr に分離される。
;; サーバ未起動でも mo は自身をデーモン化して即座に返るため call-process で問題ない。

(defvar my/mo-program "mo"
  "mo (k1LoW/mo) の実行ファイル名。")

(defvar my/mo-use-project-target t
  "非 nil なら project のルート名を mo の --target グループ名として使う。")

(defun my/mo--target-args (&optional project)
  "PROJECT (省略時は現在の project) 名を --target 引数のリストとして返す。
project 外なら nil。

PROJECT を受け取れるようにしてあるのは、`my/mo-watch-project' が
`project-current' にプロンプトを許して取得した instance を、ここでも
使い回す必要があるため。引き直すと元バッファの `default-directory'
基準になり、監視対象とグループがずれる。

グループ名に root の basename を使うのは、--target が mo の URL パス
\(http://localhost:6275/<target>) とサイドバーのラベルにそのまま出るため。
同名 root (例: ~/work/docs と ~/archive/docs) は同じグループに混ざるが、
一意性より可読性を優先した意図的なトレードオフ。ハッシュや UUID に
置き換えないこと。グループ分け自体が不要なら
`my/mo-use-project-target' を nil にする。"
  (when my/mo-use-project-target
    (when-let* ((current (or project (project-current)))
                (root (project-root current)))
      (list "--target" (file-name-nondirectory (directory-file-name root))))))

(defun my/mo--call (args &optional input)
  "mo を ARGS で実行し、標準出力を文字列で返す。
INPUT が非 nil なら、その文字列を mo の標準入力へ渡す。
リージョンではなく文字列を受け取るのは、`with-temp-buffer' の内側では
`call-process-region' の領域指定が一時バッファ基準になってしまうため。"
  (unless (executable-find my/mo-program)
    (user-error "mo が PATH にありません (home.nix の mo-viewer を参照)"))
  (with-temp-buffer
    ;; DESTINATION を (BUFFER nil) にして stderr の進捗メッセージを捨てる。
    (let ((status (if input
                      ;; START が文字列の場合 END は無視される。
                      (apply #'call-process-region input nil my/mo-program
                             nil (list t nil) nil args)
                    (apply #'call-process my/mo-program
                           nil (list t nil) nil args))))
      (unless (eq status 0)
        (user-error "mo が exit code %s で失敗しました" status))
      (buffer-string))))

(defun my/mo--browse (output &optional group)
  "mo --json の OUTPUT から URL を取り出し `browse-url' で開く。
既定ではファイル個別の URL (…/?file=<hash>) を開く。
GROUP が非 nil なら、代わりにそのグループの一覧 (…/<group>) を開く。

グループ URL を JSON から作らずベース URL と GROUP から組み立てるのは、
既に登録済みのファイル・パターンを再登録したときに mo が files:[] を返し、
JSON からはグループを特定できないため。"
  (let* ((json (json-parse-string output :object-type 'alist :array-type 'list))
         (base (alist-get 'url json))
         (url (if group
                  (concat base "/" group)
                (or (alist-get 'url (car (alist-get 'files json))) base))))
    (unless base
      (user-error "mo の JSON 出力から URL を取得できませんでした"))
    (browse-url url)
    (message "mo: %s" url)))

(defun my/mo-send-region (start end)
  "START..END (リージョン未選択ならバッファ全体) を標準入力で mo に渡して開く。
実ファイルではないためライブリロードは効かない。一時的なプレビュー用。"
  (interactive (if (use-region-p)
                   (list (region-beginning) (region-end))
                 (list (point-min) (point-max))))
  (my/mo--browse
   (my/mo--call (append '("--json" "--no-open") (my/mo--target-args))
                (buffer-substring-no-properties start end))))

(defun my/mo-open ()
  "現在のバッファの Markdown を mo で開く。
ファイルを訪問していればそれを保存してから mo に渡すので、以降は保存するだけで
ブラウザ側が追従する。

以下の場合は `my/mo-send-region' (標準入力) にフォールバックする。
この経路では mo 側に実ファイルが無いためライブリロードは効かない。
  - ファイルを訪問していないバッファ
  - リージョン選択中
  - TRAMP 越しのリモートファイル。mo はローカルプロセスなので
    /ssh:host:/path/file.md をそのまま渡しても file not found で失敗する
    (consult-tramp を使うため実際に起こりうる)。"
  (interactive)
  (cond
   ((or (use-region-p) (not buffer-file-name))
    (call-interactively #'my/mo-send-region))
   ((file-remote-p buffer-file-name)
    (my/mo-send-region (point-min) (point-max))
    ;; my/mo--browse の URL 表示を上書きしてでも、劣化していることを伝える。
    (message "mo: リモートファイルのため内容のみ送信しました (ライブリロード不可)"))
   (t
    (when (buffer-modified-p)
      (save-buffer))
    (my/mo--browse
     (my/mo--call (append '("--json" "--no-open")
                          (my/mo--target-args)
                          (list (expand-file-name buffer-file-name))))))))

(defun my/mo-close ()
  "現在のファイルを mo のセッションから外す。"
  (interactive)
  (unless buffer-file-name
    (user-error "ファイルを訪問していないバッファです"))
  ;; リモートファイルはそもそもパスで mo に登録されない (my/mo-open が標準入力
  ;; へ回す)。渡しても mo 側は該当なしで終わるのに closed と報告してしまうため、
  ;; ここで弾く。
  (when (file-remote-p buffer-file-name)
    (user-error "リモートファイルは mo のセッションに入っていません"))
  (my/mo--call (append '("--close")
                       (my/mo--target-args)
                       (list (expand-file-name buffer-file-name))))
  (message "mo: closed %s" (file-name-nondirectory buffer-file-name)))

(defun my/mo-watch-project ()
  "project 配下の Markdown を再帰的に mo の監視対象に加え、一覧を開く。
--watch なので、以後そのツリーに追加された .md も自動でセッションに入る。"
  (interactive)
  ;; project-current に t を渡すと project 外のバッファでもプロンプトで選べる。
  ;; その instance を my/mo--target-args にも渡すこと。渡さないと --target 側
  ;; だけ元バッファの default-directory で引き直されて nil になり、監視対象は
  ;; 選んだ root なのにグループは mo 既定の default という食い違いが起きる。
  (let* ((project (project-current t))
         (root (project-root project))
         (target-args (my/mo--target-args project)))
    ;; mo はローカルプロセスなのでリモート root は監視できない。渡しても
    ;; file not found で exit 1 になり、stderr を捨てている都合で理由の
    ;; 分からないエラーになるため、ここで明示的に弾く。
    (when (file-remote-p root)
      (user-error "リモート project (%s) は mo で監視できません" root))
    (my/mo--browse
     (my/mo--call (append '("--json" "--no-open" "--watch" "--recursive")
                          target-args
                          (list (expand-file-name root))))
     (cadr target-args))))

(defun my/mo-status ()
  "起動中の mo サーバの一覧を表示する。"
  (interactive)
  (message "%s" (string-trim (my/mo--call '("--status")))))

(defun my/mo-shutdown ()
  "mo サーバを停止する。セッションは保存され、次回起動時に復元される。"
  (interactive)
  (my/mo--call '("--shutdown"))
  (message "mo: shutdown"))

(use-package polymode
  :ensure (:host github :repo "polymode/polymode")
  :defer t)

(use-package poly-markdown
  :ensure (:host github :repo "polymode/poly-markdown")
  :defer t)

;;;; ============================================================
;;;; Flycheck
;;;; ============================================================
;; global-flycheck-mode もフックも使っていない (M-x flycheck-mode は autoload) ので
;; 起動時には読み込まない。読み込むと 0.3 秒ほどかかる。
(use-package flycheck
  :ensure t
  :defer t)

;;;; ============================================================
;;;; LSP (lsp-bridge)
;;;; ============================================================
;; lsp-bridge は外部 Python サーバー (epc 経由) で動作する補完/LSP クライアント。
;; Python 依存は uv で ~/.local/share/lsp-bridge/.venv に隔離管理する
;; (modules/emacs/lsp-bridge/pyproject.toml と default.nix の
;; home.activation.lspBridgeUvSync を参照)。
;; PHP は phpactor、その他は lsp-bridge 同梱の langserver/*.json で解決する。

(use-package yasnippet
  :ensure t
  :config
  (yas-global-mode 1))

(use-package posframe
  :ensure t)

(use-package lsp-bridge
  :ensure (:host github :repo "manateelazycat/lsp-bridge"
                 :files (:defaults "*.py" "core" "acm" "icons" "langserver" "resources"))
  :after (yasnippet posframe)
  ;; 起動時には読み込まない (0.17 秒ほどかかる)。下の :init で対象モードのフックに
  ;; my/lsp-bridge-lazy-enable を仕込み、最初に開いたバッファで読み込む。
  ;; M-. 等の :bind も autoload なので、押した時点で読み込まれる。
  :defer t
  :bind (("M-." . lsp-bridge-find-def)
         ("M-," . lsp-bridge-find-def-return)
         ([remap xref-find-definitions] . lsp-bridge-find-def)
         ([remap xref-go-back]          . lsp-bridge-find-def-return)
         ([remap xref-pop-marker-stack] . lsp-bridge-find-def-return))
  :init
  (setq lsp-bridge-python-command
        (expand-file-name "~/.local/share/lsp-bridge/.venv/bin/python"))
  ;; PHP は phpactor を使用 (langserver/phpactor.json が同梱されている)
  (setq lsp-bridge-php-lsp-server "phpactor")
  ;; モードライン表示は "橋" にする (PR #751 で defcustom 化された lighter)。
  ;; commit ba34436 でデフォルトが " 橋" → " LSPB" に変わったが、好みで戻す。
  (setq lsp-bridge-mode-lighter " 橋")
  ;; 対象モードを明示。csharp-ts-mode 等は LSP を入れていないので除外する。
  (setq lsp-bridge-default-mode-hooks
        '(php-ts-mode-hook
          typescript-ts-mode-hook tsx-ts-mode-hook
          js-ts-mode-hook
          bash-ts-mode-hook
          yaml-mode-hook yaml-ts-mode-hook
          json-ts-mode-hook
          ;; .html / .tpl / .vue / .twig は web-mode に割り当てているため
          ;; (web-mode セクション参照)、HTML 系は web-mode-hook で起動する。
          ;; lsp-bridge も html-mode 系のサーバー解決を持たず web-mode-hook を
          ;; デフォルト対象としている (lsp-bridge.el)。
          web-mode-hook
          css-ts-mode-hook
          dockerfile-ts-mode-hook
          nix-mode-hook
          ;; emacs-lisp は外部 LSP サーバーを使わず lsp-bridge 内蔵の
          ;; elisp symbol 同期 (lsp-bridge-elisp-symbols-update) で補完する。
          emacs-lisp-mode-hook))
  ;; 遅延読み込みの入口。global-lsp-bridge-mode は lsp-bridge 本体と acm を読まないと
  ;; 呼べないので、代わりに対象モードのフックへ軽い関数を仕込む。最初に呼ばれたら
  ;; フックから外して lsp-bridge を読み込み (:config の global-lsp-bridge-mode が
  ;; 以降のバッファ用のフックを積む)、実行中のフックには間に合わないので現在の
  ;; バッファだけ global-lsp-bridge-mode と同じ条件で lsp-bridge-mode を有効にする。
  ;; *scratch* (lisp-interaction-mode は emacs-lisp-mode の派生で emacs-lisp-mode-hook
  ;; が走る) では読み込まない。起動直後に読み込まれて遅延の意味が無くなるため。
  ;; NOTE: upstream の global-lsp-bridge-mode の判定が変わったら追従が必要。
  (defun my/lsp-bridge-lazy-enable ()
    "最初の対象バッファで lsp-bridge を読み込み、そのバッファで有効にする。"
    (unless (derived-mode-p 'lisp-interaction-mode)
      (dolist (hook lsp-bridge-default-mode-hooks)
        (remove-hook hook #'my/lsp-bridge-lazy-enable))
      (require 'lsp-bridge)
      (when (cl-every (lambda (pred)
                        (lsp-bridge-check-predicate pred "global-lsp-bridge-mode"))
                      lsp-bridge-enable-predicates)
        (lsp-bridge-mode 1))))
  (dolist (hook lsp-bridge-default-mode-hooks)
    (add-hook hook #'my/lsp-bridge-lazy-enable))
  :config
  ;; doom-modeline は minor-mode lighter を描画しない (doom-modeline-minor-modes nil) ため、
  ;; lsp-bridge-mode-lighter を設定しても画面には出ない。実際に見えているのは
  ;; mode-line-misc-info に積まれる lsp-bridge--mode-line-format の出力 ("lsp-bridge")。
  ;; そこで misc-info 側も lighter (= "橋") で描画するよう差し替える。
  ;; defun での直接再定義ではなく advice-add :override を使う。再定義は lsp-bridge
  ;; 再読み込み時に upstream 定義へ巻き戻るが、advice は再定義をまたいで残る。
  ;; stringp ガードは redisplay 毎に走るため、非文字列設定でも string-trim が
  ;; 落ちないようにする保険 (boundp は同一ファイル由来で常に bound のため省略)。
  ;; NOTE: upstream の lsp-bridge--mode-line-format 定義が変わったら追従が必要。
  (defun my/lsp-bridge--mode-line-format ()
    "Compose the LSP-bridge's mode-line (lsp-bridge-mode-lighter を表示する版)."
    (when (and lsp-bridge-server
               (stringp lsp-bridge-mode-lighter))
      (propertize (string-trim lsp-bridge-mode-lighter)
                  'face (if (lsp-bridge-process-live-p)
                            'lsp-bridge-alive-mode-line
                          'lsp-bridge-kill-mode-line))))
  (advice-add 'lsp-bridge--mode-line-format :override #'my/lsp-bridge--mode-line-format)
  ;; *scratch* では有効にしない (my/lsp-bridge-lazy-enable のコメント参照)。
  ;; M-. で読み込まれた後に *scratch* を作り直した場合もこの条件で外れる。
  (defun my/lsp-bridge--not-lisp-interaction-p ()
    (not (derived-mode-p 'lisp-interaction-mode)))
  (add-to-list 'lsp-bridge-enable-predicates #'my/lsp-bridge--not-lisp-interaction-p t)
  (global-lsp-bridge-mode))

;;;; ============================================================
;;;; Programming languages
;;;; ============================================================

;;; TypeScript
(use-package typescript-ts-mode
  :ensure nil
  :mode "\\.ts\\'")

(use-package tsx-ts-mode
  :ensure nil
  :mode "\\.tsx\\'")

;;; jq
(use-package jq-mode
  :ensure (:host github :repo "ljos/jq-mode"))

;;; web-mode (user fork)
(use-package web-mode
  :ensure (:host github :repo "nanasess/web-mode" :branch "eccube-engine")
  :mode (("\\.tpl\\'" . web-mode)
         ("\\.vue\\'" . web-mode)
         ("\\.twig\\'" . web-mode)
         ("\\.html\\'" . web-mode))
  :custom
  (web-mode-enable-block-face t)
  (web-mode-enable-current-column-highlight nil)
  (web-mode-enable-auto-indentation nil)
  :hook (web-mode . (lambda ()
                      (when (string-equal "tpl" (file-name-extension buffer-file-name))
                        (web-mode-set-engine "eccube")))))

;;; JSON
(use-package json-ts-mode
  :ensure nil
  :mode "\\.json\\'"
  :init
  ;; OWASP ZAP の Zest スクリプト (*.zst) は中身が JSON。auto-mode-alist では
  ;; jka-compr が .zst を剥がして残りの名前で判定するためモードが付かない。
  ;; 内容で判定する magic-mode-alist に、.zst かつ先頭が "{" のときだけ足す
  ;; (平文で開けるのは jka-cmpr-hook の advice による)。
  (add-to-list 'magic-mode-alist
               (cons (lambda ()
                       (and buffer-file-name
                            (string-match-p "\\.zst\\'" buffer-file-name)
                            (looking-at-p "[ \t\n\r]*{")))
                     #'json-ts-mode)))

;;; Shell scripts
;; sh-mode に決まったあと bash-ts-mode へリマップする。bash-ts-mode 自体が
;; shebang などから bash/sh でないと判断した場合は sh--redirect-bash-ts-mode
;; advice で sh-mode に戻るため、zsh/csh 等は安全にフォールバックする。
(use-package sh-script
  :ensure nil
  :init
  (add-to-list 'major-mode-remap-alist '(sh-mode . bash-ts-mode)))

;;; CSS
;; :defer t が無いと起動時に require される。Emacs 31 の css-mode は
;; eww → shr → browse-url まで読み込み、`emacs -Q' でも 1.5 秒かかるため遅延させる。
(use-package css-mode
  :ensure nil
  :defer t
  :init
  (add-to-list 'major-mode-remap-alist '(css-mode . css-ts-mode)))

;;; JavaScript
;; auto-mode-alist のデフォルトは `\.js[mx]?\' . javascript-mode' で、
;; javascript-mode は js-mode の defalias。major-mode-remap はエイリアスを
;; 解決しないため両方の名前でリマップする。
(use-package js
  :ensure nil
  :init
  (add-to-list 'major-mode-remap-alist '(javascript-mode . js-ts-mode))
  (add-to-list 'major-mode-remap-alist '(js-mode . js-ts-mode)))

;;; C#
;; csharp-ts-mode は内部で言語シンボル 'c-sharp を使うため、grammar は
;; libtree-sitter-c-sharp.so の名前で配置する必要がある (default.nix 参照)。
(use-package csharp-mode
  :ensure nil
  :init
  (add-to-list 'major-mode-remap-alist '(csharp-mode . csharp-ts-mode)))

;;; YAML
;; ビルトインの yaml-ts-mode は treesit-simple-indent-rules が未実装で
;; インデントが効かないため、手書きの indent ルールを持つ yaml-mode を優先する。
(use-package yaml-mode
  :ensure t
  :mode "\\.ya?ml\\'"
  :init
  (setq auto-mode-alist
        (rassq-delete-all 'yaml-ts-mode auto-mode-alist)))

;;; PHP
;; Emacs 30 内蔵 php-ts-mode を使用。grammar (php / phpdoc / html / css /
;; javascript / jsdoc) は default.nix の treesitGrammarMap で配置済み。
;; HTML/CSS/JavaScript の混在ブロックも treesit-language-at で正しくハイライトされる。
(use-package php-ts-mode
  :ensure nil
  :mode ("\\.\\(inc\\|php[s34]?\\|phtml\\)\\'" . php-ts-mode)
  :hook (php-ts-mode . (lambda ()
                         (electric-indent-local-mode t)
                         (electric-pair-local-mode t))))

;;; Groovy
(use-package groovy-mode
  :ensure (:host github :repo "Groovy-Emacs-Modes/groovy-emacs-modes"))

;;; CSV
(use-package csv-mode
  :ensure t)

;;; F#
(use-package fsharp-mode
  :ensure (:host github :repo "fsharp/emacs-fsharp-mode"))

;;; Haskell
(use-package haskell-mode
  :ensure (:host github :repo "haskell/haskell-mode")
  :custom
  (haskell-stylish-on-save t)
  :hook ((haskell-mode . turn-on-haskell-doc-mode)
         (haskell-mode . turn-on-haskell-indentation)))

;;; Dockerfile
;; Emacs 29+ ビルトインの dockerfile-ts-mode を使う。grammar は Nix 側
;; (default.nix) で libtree-sitter-dockerfile.so として配置済み。
(use-package dockerfile-ts-mode
  :ensure nil
  :mode (("/Dockerfile\\(?:\\..*\\)?\\'" . dockerfile-ts-mode)
         ("\\.[Dd]ockerfile\\'" . dockerfile-ts-mode)
         ("/Containerfile\\(?:\\..*\\)?\\'" . dockerfile-ts-mode)))

;;; Terraform
(use-package terraform-mode
  :ensure t
  :custom
  (terraform-format-on-save t))

;;; Nix
(use-package nix-mode
  :ensure t
  :mode "\\.nix\\'")

;;; Nginx
(use-package nginx-mode
  :ensure t)

;;; Mermaid
(use-package mermaid-mode
  :ensure (:host github :repo "abrochard/mermaid-mode")
  :custom
  (mermaid-output-format ".pdf")
  :bind (:map mermaid-mode-map
         ("TAB" . mermaid-indent-line)
         ("<tab>" . mermaid-indent-line)))

;;;; ============================================================
;;;; Email (Mew)
;;;; ============================================================
;; Gmail (Google Workspace) を XOAUTH2 で読み書きする。
;; elisp は elpaca (上流 kazu-yamamoto/Mew)、外部コマンド (mewl / mewencode / incm /
;; cmew / smew) は Nix の pkgs/mew.nix (modules/emacs/default.nix で home.packages に
;; 入る)。両者は同じコミットに固定してある (elpaca.lock の :ref と pkgs/mew.nix の rev)。
;;
;; 秘密情報 (OAuth2 クライアント ID / secret、master password) は 1Password に置き、
;; `op read' で実行時に解決する。このファイルに残るのは op:// 参照だけなので
;; 公開リポジトリに置ける。1Password アイテムの作り方や初回認可の手順は docs/mew.md。

(defvar my/op-read-cache (make-hash-table :test #'equal)
  "`my/op-read' の結果キャッシュ (op:// 参照 → 値)。")

(defun my/op-read (ref)
  "1Password の REF (op://vault/item/field) を `op read' で解決して返す。
結果は Emacs セッション内でキャッシュし、1Password の承認ダイアログが
繰り返し出ないようにする。失敗時は op の stderr を添えて `user-error' を出す
(1Password が起動していない / ロック中 / アイテムやフィールドが無い等)。"
  (or (gethash ref my/op-read-cache)
      (let ((errfile (make-temp-file "op-read-stderr")))
        (unwind-protect
            (with-temp-buffer
              (let ((status (call-process "op" nil (list t errfile) nil
                                          "read" "--no-newline" ref)))
                (unless (eq status 0)
                  (user-error "op read %s に失敗 (exit %s): %s"
                              ref status
                              (with-temp-buffer
                                (insert-file-contents errfile)
                                (string-trim (buffer-string)))))
                ;; フィールドが未入力でも op read は exit 0 で空文字を返すので、
                ;; 空のまま使って認証に失敗する前にここで止める (キャッシュもしない)。
                (when (string-empty-p (buffer-string))
                  (user-error "op read %s の値が空です。1Password でフィールドを入力してください" ref))
                (puthash ref (buffer-string) my/op-read-cache)))
          (delete-file errfile)))))

(defconst my/mew-op-item "op://Personal/Mew Gmail XOAUTH2"
  "Mew の秘密情報を置いた 1Password アイテム。
フィールドは client-id / client-secret (Google Cloud の OAuth クライアント) と
password (Mew の master password。`~/Mail/.mew-passwd.gpg' の暗号化キー)。")

(defun my/mew-setup-oauth2 ()
  "OAuth2 クライアント ID / secret を 1Password から取り込む (`mew-init-hook')。
Emacs 起動時ではなく `M-x mew' の初回に解決するので、起動のたびに 1Password の
承認が出ることはない。失敗しても hook なので、1Password 側を直してもう一度
`M-x mew' すればよい。ケースは default 1 つなのでグローバル変数で足りる。"
  (setq mew-oauth2-client-id (my/op-read (concat my/mew-op-item "/client-id"))
        mew-oauth2-client-secret (my/op-read (concat my/mew-op-item "/client-secret"))))

(defun my/mew-read-passwd-from-op (orig prompt)
  "master password のプロンプトには 1Password の値を返し、それ以外は ORIG に委ねる。
Mew は gpg 2.1+ に対して --pinentry-mode loopback を使うので、パスフレーズは
必ずこの経路 (`mew-read-passwd') を通り pinentry の GUI は出ない。
プロトコルのパスワード (IMAP / SMTP) は XOAUTH2 なので聞かれない。"
  (if (string-match-p "[Mm]aster password" prompt)
      (my/op-read (concat my/mew-op-item "/password"))
    (funcall orig prompt)))

(defvar my/mew-oauth2-authorizing nil
  "ブラウザ認可 (`my/mew-oauth2-get-auth-code') の完了待ち中なら non-nil。
待機は `mew-oauth2-wait-auth-code' (`sit-for' のループ) なのでその間もタイマーが走る。
`my/mew-auto-update' はこれを見て、2 つ目の認可で state と待受ポートを
奪わないようにする。")

(defun my/mew-oauth2-get-auth-code (url client-id resource-url redirect-url challenge port)
  "`mew-oauth2-get-auth-code' の置き換え。引数と戻り値は上流と同じ。
上流の認可 URL には access_type=offline が無く、Google の OAuth クライアントが
「ウェブ アプリケーション」型だとリフレッシュ トークンが返らない (アクセス
トークンが切れる約 1 時間ごとにブラウザ認可が再発する。実測: 初回認可後の
:refresh_token が nil)。access_type=offline でリフレッシュ トークンを要求し、
prompt=consent で再認可時 (保存済みトークンを失った場合) も必ず発行させる。
この 2 つのパラメータと `my/mew-oauth2-authorizing' の出し入れ以外は上流
(mew-oauth2.el、上流 76e4b3b) のコピーで、state の生成もそのまま行う。上流の
リダイレクト ハンドラは state が一致しない認可コードを 400 で弾く (RFC 6749
10.12) ので、これを落とすと認可が必ず失敗する。7.1rc1 から state と認可コードは
グローバル変数ではなく待受プロセスの plist (`mew-oauth2-state' /
`mew-oauth2-code') に置かれ、`mew-oauth2-setup-redirect-handler' は (port state)
を取ってそのプロセスを返す。旧版のコピーのままだと引数の数のエラーを
`condition-case' が握りつぶし、認可が黙って失敗する。上流 #370 から、ブラウザの
待機は `mew-oauth2-wait-auth-code' (C-g と `mew-oauth2-auth-timeout' で中断できる) に
なった。Mew を更新したら上流の
本体と差分が開いていないか確認すること。"
  ;; 認可の中で別の認可が始まった場合 (待機中もタイマーや他接続の filter が
  ;; 走る) は上流と同じく断る。PORT で待ち受けられるのは 1 つだけ。
  (if (process-status (mew-oauth2-redirect-handler-name port))
      (progn
        (message "OAuth2: another authorization is in progress")
        "")
    (let* ((state (mew-oauth2-random-string))
           (url-params
            (concat
             url
             "?response_type=code"
             "&client_id=" (url-hexify-string client-id)
             "&scope=" (url-hexify-string resource-url)
             "&redirect_uri=" (url-hexify-string redirect-url)
             "&state=" state
             "&code_challenge=" challenge
             "&code_challenge_method=S256"
             "&access_type=offline"
             "&prompt=consent")))
      (setq my/mew-oauth2-authorizing t)
      ;; 認可を途中でやめてもリッスン ソケットは閉じる (閉じないとポートが
      ;; セッション中ずっと塞がる)。上流と同じ unwind-protect。
      (unwind-protect
          (condition-case err
              (let ((server (mew-oauth2-setup-redirect-handler port state)))
                (browse-url url-params)
                (or (mew-oauth2-wait-auth-code server)
                    (progn
                      (message "OAuth2: no answer from the browser in %d seconds"
                               mew-oauth2-auth-timeout)
                      "")))
            (error (message "OAuth2: %s" (error-message-string err)) "")
            (quit (message "OAuth2: the authorization was canceled") ""))
        (setq my/mew-oauth2-authorizing nil)
        (mew-oauth2-cleanup-redirect-handler port)))))

(defun my/mew-browse-url-open-gmail ()
  "現在のケースのドメインの Gmail (Google Workspace) をブラウザで開く。"
  (interactive)
  (browse-url (concat "https://mail.google.com/a/"
                      (mew-mail-domain (mew-sinfo-get-case)))))

(defun my/mew-cite-region-p ()
  "`mew-draft-cite' が Message バッファのリージョンを引用する状況なら non-nil。
判定は上流 `mew-draft-cite' (mew-draft.el) の引用元バッファの選び方とリージョン
条件のコピー。Mew はマークが非アクティブでも、マークがあって point と違えば
リージョン引用にするので、`region-active-p' では判定しない。Mew を更新したら
上流の条件と差分が開いていないか確認すること。"
  (let ((buf (or mew-message-citation-buffer
                 (if (get-buffer (mew-buffer-message))
                     (mew-buffer-message)
                   mew-message-last-buffer))))
    (and (not mew-cite-ignore-region)
         buf (get-buffer buf)
         (with-current-buffer buf
           (let ((mark-active t))
             (and (mew-mark)
                  (/= (point) (mew-mark))
                  ;; `mew-mouse-region-p' は `mouse-region-match' が無い環境では
                  ;; マクロなので、関数として呼ばずに元の関数を直接見る。
                  (not (and mew-cite-ignore-mouse-region
                            (fboundp 'mouse-region-match)
                            (mouse-region-match)))))))))

(defun my/mew-draft-cite-region-without-label (orig &rest args)
  "リージョンを引用するときだけ引用ラベル (From: / Subject: / Date:) を付けない。
全文引用は帰属表示 (ラベル) 付き、一部を抜き出すインライン返信は `>' だけ、
という使い分けにする。`mew-cite-strings' は `mew-cite-fields' が nil なら空文字を
返すので、リージョン引用のときだけ nil に束縛して ORIG を呼ぶ。"
  (defvar mew-cite-fields)
  (let ((mew-cite-fields (if (my/mew-cite-region-p) nil mew-cite-fields)))
    (apply orig args)))

(defcustom my/mew-auto-update-interval 300
  "%inbox を裏で update する間隔 (秒)。nil なら自動 update しない。
Emacs の起動 (daemon を含む) から `my/mew-auto-update-initial-delay' 秒後に
1 回目を行い、以降この間隔で繰り返す。"
  :type '(choice (const :tag "無効" nil) integer)
  :group 'mew)

(defcustom my/mew-auto-update-initial-delay 10
  "Emacs 起動から 1 回目の自動 update までの秒数。"
  :type 'integer
  :group 'mew)

(defvar my/mew-auto-update-timer nil
  "`my/mew-auto-update' を呼ぶ繰り返しタイマー。")

(defun my/mew-visible-p ()
  "Mew の Summary / Virtual / Message バッファがどこかのウィンドウに出ていれば non-nil。
`mew-summary-reset' が消す Message バッファはフォルダー単位ではなくフレームと
ウィンドウ位置で決まる (`mew-buffer-message') ので、%inbox 以外のフォルダーを
読んでいる最中でも消える。Mew を使っている間はまとめて見送るために使う。"
  (catch 'found
    (walk-windows (lambda (w)
                    (when (memq (buffer-local-value 'major-mode (window-buffer w))
                                '(mew-summary-mode mew-virtual-mode mew-message-mode))
                      (throw 'found t)))
                  'no-minibuf 'visible)
    nil))

(defun my/mew-auto-update ()
  "%inbox を裏で update する (summary の `s' の update と同じ)。
`my/mew-auto-update-timer' から呼ぶ。Mew が未起動なら初期化してから summary を
作る。その際の 1Password の承認 (OAuth2 クライアント / master password) は
`M-x mew' と同じ経路で、セッション中 1 回だけ出る (`my/op-read' のキャッシュ)。

上流の `mew-init' と `mew-summary-reset' はウィンドウ構成を書き換える
(`switch-to-buffer' / `mew-window-configure') ので `save-window-excursion' で包む。
`mew-summary-reset' は Message バッファも消すため、Mew の Summary / Message が
どこかのウィンドウに表示されている間 (= 読んでいる最中) は何もしない
(`my/mew-visible-p')。そのときは従来どおり手で `s' / `i' する。ミニバッファ使用中、
ブラウザ認可の待機中 (`my/mew-oauth2-authorizing')、Mew の別プロセスが動いている
間も見送る。
`mew-summary-scan-boot' は `mew' が内部で呼ぶ関数なので、Mew を更新したら
存在と引数 (proto case) を確認すること。"
  (condition-case err
      (unless (or (> (minibuffer-depth) 0)
                  my/mew-oauth2-authorizing
                  (my/mew-visible-p))
        (require 'mew)
        ;; master password は IMAP の filter 内 (XOAUTH2 の認証文字列を作るとき) にも
        ;; 読まれるが、そこで 1Password を拒否すると error がこの condition-case に
        ;; 届かず、summary のロックが接続を閉じるまで残る。接続を張る前に同期的に
        ;; 読んでおき、拒否はここで捕まえて次の周期に回す。
        (my/op-read (concat my/mew-op-item "/password"))
        (save-window-excursion
          (unless mew-init-p (mew-init))
          (mew-passwd-setup-master)
          (let* ((case mew-case)
                 (proto (mew-proto case))
                 (inbox (mew-case-folder case (mew-proto-inbox-folder proto case)))
                 (buf (get-buffer inbox)))
            (if (null buf)
                ;; summary がまだ無い: `mew' を mew-auto-get t で呼んだときと同じ起動処理
                (mew-summary-scan-boot proto case)
              (with-current-buffer buf
                (when (mew-summary-exclusive-p 'no-msg)
                  (mew-summary-ls nil nil 'update)))))))
    (error (message "Mew の自動 update に失敗: %s" (error-message-string err)))))

(defun my/mew-auto-update-start ()
  "`my/mew-auto-update' の繰り返しタイマーを張る (`elpaca-after-init-hook')。"
  (interactive)
  (when (timerp my/mew-auto-update-timer)
    (cancel-timer my/mew-auto-update-timer))
  (setq my/mew-auto-update-timer
        (and my/mew-auto-update-interval
             (run-with-timer my/mew-auto-update-initial-delay
                             my/mew-auto-update-interval
                             #'my/mew-auto-update))))

;; emacs --batch (CI の init.el 読み込みテスト) では張らない
(unless noninteractive
  (add-hook 'elpaca-after-init-hook #'my/mew-auto-update-start))

(use-package mew
  :ensure (:host github :repo "kazu-yamamoto/Mew")
  :commands (mew mew-send)
  :hook (mew-init . my/mew-setup-oauth2)
  :bind (:map mew-message-mode-map
         ("M-<down-mouse-1>" . mew-browse-url-at-mouse)
         ("<return>" . mew-browse-url-at-point)
         :map mew-draft-mode-map
         ("M-<down-mouse-1>" . mew-browse-url-at-mouse)
         :map mew-summary-mode-map
         ("C-c RET" . my/mew-browse-url-open-gmail))
  :custom
  ;; C-c C-e で HTML パートを xwidget-webkit で開く (上流の既定は nil = 外部ブラウザ)。
  ;; 外部リソースは読まない。信頼するメールだけ C-u C-u C-c C-e で読み込む (docs/mew.md)
  (mew-html-ext-use-xwidget t)
  ;; アカウントは Gmail 1 本なので default ケースだけ。秘密情報 (oauth2-client-id /
  ;; oauth2-client-secret) はここには書かず my/mew-setup-oauth2 が入れる。
  ;; oauth2-redirect-url は Google Cloud 側の OAuth クライアント (デスクトップ アプリ) の
  ;; ループバック リダイレクトで、Mew がこのポートで認可コードを受け取る。
  ;; SMTP は 465 (implicit TLS)。旧環境の Smtplog で実績があるのはこちら。
  (mew-config-alist
   '((default
      (proto            "%")
      (name             "Kentaro Ohkouchi")
      (user             "ohkouchi")
      (mail-domain      "skirnir.co.jp")
      (imap-server      "imap.gmail.com")
      (imap-user        "ohkouchi@skirnir.co.jp")
      (imap-ssl         t)
      (imap-ssl-port    993)
      (imap-auth-list   ("XOAUTH2"))
      (imap-trash-folder "%[Gmail]/ゴミ箱")
      (imap-spam-folder "%[Gmail]/迷惑メール")
      (imap-delete      nil)
      (imap-size        0)
      (imap-header-only t)
      (smtp-server      "smtp.gmail.com")
      (smtp-user        "ohkouchi@skirnir.co.jp")
      (smtp-auth        t)
      (smtp-ssl         t)
      (smtp-ssl-port    465)
      (smtp-auth-list   ("XOAUTH2"))
      (oauth2-redirect-url  "http://localhost:28080")
      (oauth2-redirect-port 28080))))
  ;; TLS は GnuTLS 直結 (Mew 6.10 以降)。stunnel は使わない。
  (mew-ssl-default 'native)
  ;; OAuth2 のアクセス / リフレッシュ トークンは Mew のパスワード機構で保存される。
  ;; 永続化されるのは master password 方式 (~/Mail/.mew-passwd.gpg に gpg 対称暗号) の
  ;; ときだけで、auth-source 方式はトークン (hash-table) を扱えず毎回ブラウザ認可になる。
  ;; master password 自体は my/mew-read-passwd-from-op が 1Password から供給する。
  (mew-use-master-passwd t)
  (mew-master-passwd-type 'master)
  ;; summary
  (mew-use-unread-mark t)
  (mew-summary-form '(type (5 date) " " (19 from) " " t (30 subj) "|" (20 body)))
  (mew-addrbook-for-summary 'name)
  ;; draft は auto-save しない (auto-save-mode に渡す値なので -1 で無効)
  (mew-draft-mode-auto-save -1)
  ;; マークが付いていないメッセージだけ自動 refile する
  (mew-refile-auto-refile-skip-any-mark t)
  ;; M-x mew 自体は取得しない (取得は my/mew-auto-update が裏で定期的に行う)
  (mew-auto-get nil)
  :init
  ;; メッセージファイルに .mew を付ける。既存の ~/Mail は 1.mew 形式で保存されて
  ;; いるので、変えると読めなくなる。
  (setq mew-use-suffix t)
  ;; スレッドのインデント文字列。日本語環境では mew-lang-jp.el が defvar で
  ;; ["┣" "┗" "┃" "　"] に差し替えるが、この環境の文字幅 (docs/eaw-width.md:
  ;; 罫線は GUI / tty とも幅 1、全角空白 U+3000 は幅 2) では 4 要素の幅が揃わず
  ;; mew-thread-setup が "All members of mew-thread-indent-strings must have the
  ;; same length" で M-x mew ごと止まる。幅の方針に依存しない ASCII に固定する
  ;; (旧 dotfiles の .mew.el と同じ値)。
  ;; :custom では効かない: mew-lang-jp.el (mew-env.el が require) の defvar が
  ;; mew-thread.el の defcustom より先に束縛し、defcustom は既存の現在値を優先する
  ;; (custom-initialize-reset) ため、custom テーマ経由の値は捨てられる。
  ;; 読み込み前に setq で束縛しておけば defvar / defcustom とも上書きしない。
  (setq mew-thread-indent-strings [" +" " +" " |" "  "])
  :config
  (advice-add 'mew-read-passwd :around #'my/mew-read-passwd-from-op)
  ;; トークン取得 / 更新 (mew-oauth2-get-access-token / -refresh-access-token) は
  ;; 上流に任せる。秘密情報が curl の引数に載る問題は上流 66261fb (PR #235) が
  ;; mew-oauth2-post で解決した (mode 600 の一時ファイルに本文を書いて
  ;; `--data @file' で渡す)。値の url-hexify も上流 mew-oauth2-params が行う。
  ;; 認可 URL に access_type=offline / prompt=consent を足す (my/mew-oauth2-get-auth-code 参照)
  (advice-add 'mew-oauth2-get-auth-code :override #'my/mew-oauth2-get-auth-code)
  ;; C-c C-y: 全文引用はラベル付き、リージョン引用はラベル無し
  (advice-add 'mew-draft-cite :around #'my/mew-draft-cite-region-without-label)
  ;; macOS (NS) では Finder から draft へファイルをドロップして添付できるようにする
  (when (featurep 'ns)
    (define-key mew-draft-mode-map [ns-drag-file]
                (lambda ()
                  (interactive)
                  (let ((f (car ns-input-file)))
                    (setq ns-input-file (cdr ns-input-file))
                    (dnd-handle-one-url (get-buffer-window) 'copy
                                        (concat "file://" f)))))))

;;;; ============================================================
;;;; Misc tools
;;;; ============================================================
(use-package bui
  :ensure (:host github :repo "alezost/bui.el"))

(use-package popwin
  :ensure t)

(use-package sqlite-dump
  :ensure (:host github :repo "nanasess/sqlite-dump")
  :mode "\\.\\(db\\|sqlite\\)\\'"
  :init
  (modify-coding-system-alist 'file "\\.\\(db\\|sqlite\\)\\'" 'raw-text-unix))

(use-package fosi
  :ensure (:host github :repo "hotoku/fosi" :branch "main"
           :files ("elisp/*.el"))
  :commands fosi)

(use-package shell-maker
  :ensure (:host github :repo "xenodium/shell-maker" :branch "main"))

(use-package mcp
  :ensure (:host github :repo "lizqwerscott/mcp.el"))

(use-package wakatime-mode
  :ensure t
  :hook (after-init . global-wakatime-mode)
  :custom
  (wakatime-cli-path (executable-find "wakatime-cli")))

(use-package recentf-ext
  :ensure t
  :custom
  (recentf-max-saved-items 50000)
  :hook (after-init . recentf-mode))

(use-package auto-save-buffers-enhanced
  :ensure (:host github :repo "kentaro/auto-save-buffers-enhanced")
  :custom
  (auto-save-buffers-enhanced-interval 30)
  (auto-save-buffers-enhanced-save-scratch-buffer-to-file-p t)
  (auto-save-buffers-enhanced-file-related-with-scratch-buffer
   (concat external-directory "howm/scratch.txt"))
  :config
  (auto-save-buffers-enhanced t)
  :bind ("C-x a s" . auto-save-buffers-enhanced-toggle-activity))

(use-package gcmh
  :ensure t
  :demand t
  :custom
  (gcmh-verbose t)
  :config
  (gcmh-mode 1))

;;;; ============================================================
;;;; Minibuffer extras
;;;; ============================================================
;; ddskk の skk-define-minibuffer-maps 相当: ミニバッファでも確定キーは
;; C-j (本体の nskk-mode-map と同じ) に統一する。
(bind-key "C-j" #'nskk-kakutei minibuffer-local-map)
(bind-key "C-j" #'nskk-kakutei minibuffer-local-completion-map)
(bind-key "C-j" #'nskk-kakutei minibuffer-local-ns-map)

;; npm i -g vscode-json-languageserver
;; for json format
;; see https://qiita.com/saku/items/d97e930ffc9ca39ac976
(defun jq-format (beg end)
  (interactive "r")
  (shell-command-on-region beg end "jq ." nil t))

;;;; ============================================================
;;;; Finalize
;;;; ============================================================
(elpaca-wait)

;; Generate lock file: ELPACA_WRITE_LOCK=1 emacs --init-directory .emacs.d --batch
;; Generate lock file: ELPACA_WRITE_LOCK=1 emacs --init-directory .emacs.d -l .emacs.d/early-init.el -l .emacs.d/init.el --batch
(when (getenv "ELPACA_WRITE_LOCK")
  (elpaca-write-lock-file elpaca-lock-file))

(ffap-bindings)
(setq gc-cons-percentage 0.1)
(setq file-name-handler-alist my/saved-file-name-handler-alist)

;; Local Variables:
;; no-byte-compile: t
;; no-native-compile: t
;; no-update-autoloads: t
;; End:
