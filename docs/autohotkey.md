# Windows の Emacs 風キー割り当て (AutoHotkey v2)

wsl-nixos の Windows 側で、Ctrl+A/B/E/F/N/P を Home / ← / End / → / ↓ / ↑ に割り当てている。
スクリプトは `modules/autohotkey/keybindings.ahk` で、`modules/wsl` の `home.activation.autohotkey` が
Startup フォルダ (`%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\keybindings.ahk`) にコピーする。

## PowerToys Keyboard Manager から移した理由

- **アプリの除外が書けない**。PowerToys は「指定したアプリだけで有効」か「全体」の 2 択で、
  全体に掛けると WSLg (`msrdc.exe`) やターミナル (`noctty.exe`) にも効く。キーの置き換えは
  Windows 側で済んでから Linux に渡るので、Emacs には C-e が `<end>`、`C-x C-f` が `C-x <right>`、
  Mew の `C-c C-e` が `C-c <end>` として届いていた (init.el に `C-x <right>` / `C-x <end>` の
  回避策を置いていた)。AHK は `#HotIf !WinActive(...)` で除外できる。
- **Win+Shift+A / F (全選択・検索の代わり) が Windows 標準のキーに奪われていた**。AHK は低レベルの
  キーボードフックでエクスプローラーより先に受け取り、`Send` が押されている Win / Shift を離してから
  Ctrl+A / Ctrl+F を送る。Win+L のように OS が先に処理するキーは AHK でも奪えない。
- **テキストで管理できる**。PowerToys の `default.json` は PowerToys 自身が書き換える。

除外しているのは `msrdc.exe` (WSLg。Windows App のリモート デスクトップも同じプロセス名なら
一緒に除外される。未確認)、`noctty.exe`、`ghostty.exe`、`WindowsTerminal.exe`。除外先では Ctrl キーがそのまま
Linux 側に届く (zsh / Emacs が自分で C-a / C-e を解釈する)。

## セットアップ (Windows 側、初回のみ)

1. AutoHotkey v2 を winget で入れる (Windows 側の PowerShell):
   ```powershell
   winget install --id AutoHotkey.AutoHotkey --exact
   ```
   マニフェストのインストーラーは公式の GitHub Releases ([AutoHotkey/AutoHotkey](https://github.com/AutoHotkey/AutoHotkey/releases)、
   GPL-2.0) の `AutoHotkey_<ver>_setup.exe` で、SHA256 が固定されている。`.ahk` の関連付けはインストーラーが行い、
   Startup の `.ahk` はこれで起動する。更新は `winget upgrade --id AutoHotkey.AutoHotkey --exact`。
2. PowerToys の Keyboard Manager を無効にする (PowerToys の設定 → Keyboard Manager → オフ)。
   両方が同じキーをフックすると、どちらが先に処理するかが不定になる。Edge のタブ移動
   (Ctrl+H / Ctrl+L、Alt+L) も AHK に移してある。
3. `sudo nixos-rebuild switch --flake .#wsl-nixos` でスクリプトを配置し、Startup の
   `keybindings.ahk` をダブルクリックして起動する (次回からはログオン時に起動する)。

## 更新

`modules/autohotkey/keybindings.ahk` を編集して switch する。動いているスクリプトには反映されないので、
トレイアイコンの「Reload Script」か、ファイルのダブルクリック (`#SingleInstance Force` で置き換わる) で読み直す。

## 注意

- 管理者権限で動いているウィンドウには、AHK を管理者権限で動かさないとキーが届かない
  (UIPI。PowerToys も同じ)。
- 除外するアプリを足すときは、AHK 付属の Window Spy でプロセス名 (`ahk_exe`) を確かめる。
